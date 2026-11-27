# frozen_string_literal: true

RSpec.describe Feed do
  include_context "with captured warnings"

  let(:from)         { Time.new(2026, 1, 1) }
  let(:subscription) { { name: "Test", color: "#ff0000", index: 2 } }
  let(:to)           { Time.new(2027, 1, 1) }

  def dates(events)
    events.map { |event| event[:date] }
  end

  def parse(*events)
    described_class.parse(subscription, ics_calendar(*events), from, to)
  end

  describe ".parse" do
    it "makes one event for a single-day all-day event" do
      events = parse("SUMMARY:Holiday\r\nDTSTART;VALUE=DATE:20261125\r\nDTEND;VALUE=DATE:20261126")

      expect(events).to match([{ date: Date.new(2026, 11, 25), title: "Holiday", all_day: true,
                                 color: "#ff0000", feed: 2, start: an_instance_of(Time),
                                 id: an_instance_of(String), span: Date.new(2026, 11, 25)..Date.new(2026, 11, 25) }])
    end

    it "gives every day of a multi-day event the same id and the whole span" do
      events = parse("SUMMARY:Trip\r\nDTSTART;VALUE=DATE:20261120\r\nDTEND;VALUE=DATE:20261123")

      expect(events.map { |event| [event[:id], event[:span]] }.uniq)
        .to match([[an_instance_of(String), Date.new(2026, 11, 20)..Date.new(2026, 11, 22)]])
    end

    it "makes an event per day for a multi-day all-day event, treating the end as exclusive" do
      events = parse("SUMMARY:Trip\r\nDTSTART;VALUE=DATE:20261120\r\nDTEND;VALUE=DATE:20261123")

      expect(dates(events)).to eq([Date.new(2026, 11, 20), Date.new(2026, 11, 21), Date.new(2026, 11, 22)])
    end

    it "marks a timed event as not all-day with its start time" do
      events = parse("SUMMARY:Lunch\r\nDTSTART:20261120T170000Z\r\nDTEND:20261120T180000Z")

      expect(events).to match([a_hash_including(all_day: false, start: Time.utc(2026, 11, 20, 17))])
    end

    it "expands recurring events within the window" do
      events = parse("SUMMARY:Weekly\r\nDTSTART;VALUE=DATE:20261102\r\nRRULE:FREQ=WEEKLY;COUNT=3")

      expect(dates(events)).to eq([Date.new(2026, 11, 2), Date.new(2026, 11, 9), Date.new(2026, 11, 16)])
    end

    it "leaves out occurrences outside the window" do
      expect(parse("SUMMARY:Old\r\nDTSTART;VALUE=DATE:20250101")).to eq([])
    end

    it "uses a placeholder title for an event without a summary" do
      expect(parse("DTSTART;VALUE=DATE:20261125")).to match([a_hash_including(title: "(No title)")])
    end

    it "warns and returns nothing when the feed cannot be parsed" do
      allow(Icalendar::Calendar).to receive(:parse).and_raise(StandardError, "bad feed")

      expect(described_class.parse(subscription, "junk", from, to)).to eq([])
    end

    it "reports why the feed cannot be parsed" do
      allow(Icalendar::Calendar).to receive(:parse).and_raise(StandardError, "bad feed")

      described_class.parse(subscription, "junk", from, to)

      expect(Warning).to have_received(:warn).with("calendar: Test: bad feed\n", anything)
    end
  end

  describe ".dates" do
    def occurrence(start_time, end_time)
      instance_double(Icalendar::Recurrence::Occurrence, start_time: start_time, end_time: end_time)
    end

    it "is the day of the start when there is no end" do
      range = described_class.dates(occurrence(Time.new(2026, 11, 20, 9), nil), false)

      expect(range).to eq(Date.new(2026, 11, 20)..Date.new(2026, 11, 20))
    end

    it "includes the day of the end for a timed event" do
      range = described_class.dates(occurrence(Time.new(2026, 11, 20, 22), Time.new(2026, 11, 21, 1)), false)

      expect(range).to eq(Date.new(2026, 11, 20)..Date.new(2026, 11, 21))
    end

    it "stops before the end of a multi-day all-day event" do
      range = described_class.dates(occurrence(Time.new(2026, 11, 20), Time.new(2026, 11, 22)), true)

      expect(range).to eq(Date.new(2026, 11, 20)..Date.new(2026, 11, 21))
    end

    it "never ends before it starts" do
      range = described_class.dates(occurrence(Time.new(2026, 11, 20), Time.new(2026, 11, 20)), true)

      expect(range).to eq(Date.new(2026, 11, 20)..Date.new(2026, 11, 20))
    end

    it "uses the local day rather than the UTC day" do
      original = ENV.fetch("TZ", nil)

      ENV["TZ"] = "America/New_York"

      range = described_class.dates(occurrence(Time.utc(2026, 11, 21, 2), nil), false)

      ENV["TZ"] = original

      expect(range.first).to eq(Date.new(2026, 11, 20))
    end
  end
end
