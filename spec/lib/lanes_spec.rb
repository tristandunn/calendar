# frozen_string_literal: true

RSpec.describe Lanes do
  def event(id, first, last, all_day: true, title: id)
    { id: id, title: title, all_day: all_day, span: Date.new(2026, 11, first)..Date.new(2026, 11, last) }
  end

  def layout(events, days)
    by_date = events.flat_map { |item| item[:span].map { |date| [date, item] } }.group_by(&:first)
    by_date = by_date.transform_values { |pairs| pairs.map(&:last) }

    described_class.assign(days.map { |day| Date.new(2026, 11, day) }, by_date)
  end

  def ids(rows)
    rows.map { |item| item && item[:id] }
  end

  describe ".assign" do
    it "keeps a multi-day event in the same row on every day" do
      trip  = event("trip", 2, 4)
      one   = event("one", 3, 3)
      lanes = layout([trip, one], [2, 3, 4])

      expect(lanes.values.map { |rows| ids(rows) }).to eq([["trip"], %w(trip one), ["trip"]])
    end

    it "places the longest event first so shorter ones stack beneath it" do
      lanes = layout([event("short", 2, 2), event("long", 2, 4)], [2])

      expect(ids(lanes.values.first)).to eq(%w(long short))
    end

    it "leaves a gap where an earlier row's event has ended" do
      lanes = layout([event("a", 2, 2), event("b", 2, 3)], [2, 3])

      expect(lanes.values.map { |rows| ids(rows) }).to eq([%w(b a), ["b"]])
    end

    it "reuses a row once its event has ended" do
      lanes = layout([event("a", 2, 2), event("b", 3, 3)], [2, 3])

      expect(lanes.values.map { |rows| ids(rows) }).to eq([["a"], ["b"]])
    end

    it "leaves a row empty on a day when only a later row has an event" do
      lanes = layout([event("a", 2, 2), event("b", 2, 3), event("c", 3, 3)], [3])

      expect(ids(lanes.values.first)).to eq(%w(b c))
    end

    it "ignores timed events and days without events" do
      lanes = layout([event("lunch", 2, 2, all_day: false)], [2, 3])

      expect(lanes.values).to eq([[], []])
    end

    it "places events that began before the first day" do
      lanes = layout([event("trip", 1, 3)], [2, 3])

      expect(lanes.values.map { |rows| ids(rows) }).to eq([["trip"], ["trip"]])
    end
  end
end
