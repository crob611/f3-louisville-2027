# frozen_string_literal: true

# Decides which of the challenge's locations a workout belongs to.
class Locations
  OTHER = "Other"

  attr_reader :names

  def initialize(rules)
    @rules = rules
    # "The Garden" sorts under G. "Other" always comes last.
    @names = rules.keys.sort_by { |name| name.sub(/\Athe\s+/i, "").downcase } + [OTHER]
  end

  def for(event)
    by_name(event["name"].to_s.strip.downcase) ||
      (event["locationId"] ? by_id("location_ids", event["locationId"]) : by_id("ao_ids", event["orgId"])) ||
      OTHER
  end

  private

  def by_name(event_name)
    find { |rule| rule["name_starts_with"] && event_name.start_with?(rule["name_starts_with"].downcase) }
  end

  def by_id(key, id)
    find { |rule| Array(rule[key]).include?(id) }
  end

  def find
    pair = @rules.find { |_, rule| yield rule }
    pair && pair.first
  end
end
