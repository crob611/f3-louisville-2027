# frozen_string_literal: true

# Builds dist/index.html.
#   ruby build.rb                        real data (needs F3_API_KEY)
#   ruby build.rb --demo                 invented data in dist/demo.html, no key needed
#   ruby build.rb --find-region "COVA"   look up a region's org ID

require "date"
require "erb"
require "fileutils"
require "yaml"
require_relative "lib/f3_client"
require_relative "lib/locations"
require_relative "lib/stats"

Encoding.default_external = Encoding::UTF_8
ROOT = __dir__
THREADS = 4

def parse_date(value, name)
  Date.parse(value.to_s)
rescue ArgumentError
  abort "challenge.yml: #{name} must be a date like 2027-01-01"
end

def fetch_attendance(client, events)
  queue = Queue.new
  events.each { |event| queue << event["id"] }
  workers = Array.new(THREADS) do
    Thread.new do
      Thread.current.report_on_exception = false
      found = {}
      until queue.empty?
        id = begin
          queue.pop(true)
        rescue ThreadError
          break
        end
        found[id] = client.attendance(id)
      end
      found
    end
  end
  # value re-raises a worker's error, so a partial fetch never becomes a page.
  workers.map(&:value).reduce({}, :merge)
end

if ARGV[0] == "--find-region"
  F3Client.new.regions(ARGV[1].to_s).each { |org| puts "#{org["id"]}  #{org["name"]}" }
  exit
end

# to_s keeps dates as text whether or not YAML parsed them.
config = YAML.safe_load(File.read(File.join(ROOT, "challenge.yml")), permitted_classes: [Date])
ENV["TZ"] = config.fetch("time_zone")
locations = Locations.new(config.fetch("locations"))
demo = ARGV[0] == "--demo"

if demo
  require_relative "test/demo_data"
  client = DemoClient.new(config["locations"].values.flat_map { |rule| Array(rule["location_ids"]) })
  regions = [1]
  start_date = Date.today - 30
  end_date = nil
else
  key = ENV["F3_API_KEY"].to_s.strip
  regions = Array(config["region_org_ids"])
  abort "challenge.yml: add at least one ID to region_org_ids" if regions.empty?
  start_date = parse_date(config["start_date"], "start_date")
  end_date = parse_date(config["end_date"], "end_date") unless config["end_date"].to_s.empty?
  abort "F3_API_KEY is not set" if key.empty?
  abort "F3_API_KEY doesn't look like a key: it contains spaces or line breaks (#{key.length} characters)" if key.match?(/\s/)
  client = F3Client.new(api_key: key)
end

begin
  last_day = [end_date, Date.today].compact.min
  events = start_date > last_day ? [] : client.event_instances(region_org_ids: regions, from: start_date, to: last_day)
  puts "Fetching attendance for #{events.size} workouts"
  stats = Stats.new(events, fetch_attendance(client, events), locations: locations, count_co_q: config.fetch("count_co_q"),
                    only: demo ? [] : Array(config["pax"]))
rescue F3Client::Error => e
  abort "F3 API error, page not rebuilt: #{e.message}"
end

updated_at = Time.now
include ERB::Util
html = ERB.new(File.read(File.join(ROOT, "templates/index.html.erb")), trim_mode: "-").result(binding)
output = demo ? "dist/demo.html" : "dist/index.html"
FileUtils.mkdir_p(File.join(ROOT, "dist"))
File.write(File.join(ROOT, output), html)
puts "Wrote #{output}: #{stats.pax.size} PAX, #{stats.pax.sum(&:posts)} posts"
