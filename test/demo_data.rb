# frozen_string_literal: true

require "date"

# Stands in for F3Client with invented, repeatable data.
class DemoClient
  NAMES = ["Gutter Ball", "Spreadsheet", "Two Percent", "Dial-Up", "Lug Nut", "Casserole", "Mulligan", "Flat Stanley",
           "Tax Return", "Crouton", "Speed Bump", "Half Windsor", "Paper Jam", "Leftovers"].freeze

  def initialize(location_ids)
    @location_ids = location_ids + [0] # 0 is not a real location, so it lands in "Other"
  end

  def event_instances(from:, to:, **)
    (from..to).flat_map do |day|
      @location_ids.each_index.select { |i| (day.yday + i) % 6 == 0 }.map do |i|
        { "id" => day.jd * 100 + i, "orgId" => 0, "locationId" => @location_ids[i], "name" => "Workout" }
      end
    end
  end

  def attendance(id)
    random = Random.new(id)
    here = NAMES.each_index.select { |i| random.rand < 0.5 - i * 0.03 }
    q = here.sample(random: random)
    here.map { |i| { "userId" => i, "attendanceType" => i == q ? "q" : "pax", "user" => { "id" => i, "f3Name" => NAMES[i] } } }
  end
end
