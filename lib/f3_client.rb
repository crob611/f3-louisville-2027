# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

# Read-only client for the F3 Nation API (https://api.f3nation.com/docs).
class F3Client
  class Error < StandardError; end
  class NotFound < Error; end

  BASE = "https://api.f3nation.com/v1"
  CLIENT_NAME = "f3-challenge-stats"
  PAGE_SIZE = 100
  MIN_INTERVAL = 0.15 # seconds between calls: 400 a minute, under the API's limit of 500
  MAX_ATTEMPTS = 5
  NETWORK_ERRORS = [SocketError, SystemCallError, Timeout::Error, EOFError, OpenSSL::SSL::SSLError].freeze

  def initialize(api_key: nil)
    @api_key = api_key
    @throttle = Mutex.new
    @next_call_at = 0.0
  end

  def regions(name)
    get("/org", "orgTypes[0]" => "region", "searchTerm" => name, "pageSize" => PAGE_SIZE).fetch("orgs")
  end

  def event_instances(region_org_ids:, from:, to:)
    params = { "startDate" => from.to_s, "startDateTo" => to.to_s, "pageSize" => PAGE_SIZE,
               "sorting[0][id]" => "id", "sorting[0][desc]" => "false" }
    region_org_ids.each_with_index { |id, i| params["regionOrgIds[#{i}]"] = id }

    found = []
    page = 0
    loop do
      body = get("/event-instance", params.merge("pageIndex" => page))
      batch = body.fetch("eventInstances")
      found.concat(batch)
      break if batch.empty? || found.size >= body.fetch("totalCount")

      page += 1
    end
    found.uniq { |event| event.fetch("id") }
  end

  # Who actually attended (from the backblast), not who said they planned to.
  def attendance(event_instance_id)
    get("/attendance/event-instance/#{event_instance_id}", "isPlanned" => "false").fetch("attendance")
  rescue NotFound
    [] # deleted since we listed it
  end

  private

  def get(path, params)
    uri = URI("#{BASE}#{path}")
    uri.query = URI.encode_www_form(params)
    attempt = 0
    begin
      attempt += 1
      wait_for_turn
      response = request(uri)
      code = response.code.to_i
      raise NotFound, "#{path}: not found" if code == 404
      return JSON.parse(response.body) if code == 200
      raise Error, "#{path}: HTTP #{code} #{response.body.to_s[0, 200]}" unless code == 429 || code >= 500

      raise IOError, "HTTP #{code}"
    rescue IOError, *NETWORK_ERRORS => e
      raise Error, "#{path}: gave up after #{attempt} attempts (#{e.message})" if attempt >= MAX_ATTEMPTS

      sleep([response && response["Retry-After"].to_i, 2**attempt].compact.max.clamp(1, 60))
      response = nil
      retry
    end
  end

  def request(uri)
    req = Net::HTTP::Get.new(uri)
    req["Client"] = CLIENT_NAME
    req["Authorization"] = "Bearer #{@api_key}" if @api_key
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) { |http| http.request(req) }
  end

  def wait_for_turn
    delay = @throttle.synchronize do
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      turn = [now, @next_call_at].max
      @next_call_at = turn + MIN_INTERVAL
      turn - now
    end
    sleep(delay) if delay.positive?
  end
end
