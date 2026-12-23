# frozen_string_literal: true

# Turns event instances and their attendance into one entry per PAX, in name order.
class Stats
  Pax = Struct.new(:name, :posts_at, :qs_at) do
    def posts
      posts_at.values.sum
    end

    def qs
      qs_at.values.sum
    end
  end

  attr_reader :pax

  # attendance: { event instance id => attendance records from the API }
  # only: F3 names to include; empty means everyone.
  def initialize(events, attendance, locations:, count_co_q: true, only: [])
    q_types = count_co_q ? %w[q co_q] : %w[q]
    people = only.map { |name| [name.downcase, new_pax(name)] }.to_h
    @listed = people.keys

    events.each do |event|
      location = locations.for(event)
      # Someone listed twice on one workout (as PAX and as Q) still posted once.
      attendance.fetch(event["id"]).group_by { |record| key(record) }.each do |key, records|
        next unless @listed.empty? || @listed.include?(key)

        person = people[key] ||= new_pax(name(records.first) || "Unnamed PAX")
        person.posts_at[location] += 1
        person.qs_at[location] += 1 if records.any? { |r| q_types.include?(r["attendanceType"]) }
      end
    end

    @pax = people.values.sort_by { |person| person.name.downcase }
  end

  private

  # Some PAX have more than one F3 account, so people are matched by name, ignoring case.
  def key(record)
    name = name(record)&.downcase
    return record["userId"] unless name

    # "Caitlin Clark (C Squared)" matches "Caitlin Clark" on the list.
    short = name.sub(/\s*\([^)]*\)\z/, "")
    @listed.include?(short) ? short : name
  end

  def new_pax(name)
    Pax.new(name, Hash.new(0), Hash.new(0))
  end

  def name(record)
    name = record.dig("user", "f3Name").to_s.strip.squeeze(" ")
    name unless name.empty?
  end
end
