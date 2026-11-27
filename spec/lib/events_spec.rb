# frozen_string_literal: true

RSpec.describe Events do
  let(:directory)    { Dir.mktmpdir }
  let(:feed)         { ics_calendar("SUMMARY:Holiday\r\nDTSTART;VALUE=DATE:20261125") }
  let(:path)         { File.join(directory, "feed.ics") }
  let(:subscription) { { name: "Test", url: "https://example.com/a.ics", color: "#ff0000", index: 0 } }

  before do
    stub_const("CACHE_DIR", directory)
    allow(Subscriptions).to receive_messages(cache_path: path, download: nil)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  describe ".collect" do
    before do
      allow(Date).to receive(:today).and_return(Date.new(2026, 11, 20))
    end

    it "groups the events of every subscription by date" do
      File.write(path, feed)

      expect(described_class.collect([subscription], refresh: false)).to match(
        Date.new(2026, 11, 25) => [a_hash_including(title: "Holiday")]
      )
    end

    it "skips a subscription with no cached feed" do
      expect(described_class.collect([subscription], refresh: false)).to eq({})
    end

    it "sorts the events of a day with all-day ones first" do
      File.write(path, ics_calendar(
                         "SUMMARY:Late\r\nDTSTART:20261125T200000Z",
                         "SUMMARY:Early\r\nDTSTART:20261125T100000Z",
                         "SUMMARY:All day\r\nDTSTART;VALUE=DATE:20261125"
                       ))

      titles = described_class.collect([subscription], refresh: false).values.flatten.map { |event| event[:title] }

      expect(titles).to eq(["All day", "Early", "Late"])
    end

    it "downloads a missing feed when refreshing" do
      allow(Subscriptions).to receive(:download).and_return(feed)

      expect(described_class.collect([subscription], refresh: true).keys).to eq([Date.new(2026, 11, 25)])
    end
  end

  describe ".feed_text" do
    it "is nil when there is nothing cached and no refresh" do
      expect(described_class.feed_text(subscription, refresh: false)).to be_nil
    end

    it "reads the cached feed without refreshing" do
      File.write(path, "CACHED")

      expect(described_class.feed_text(subscription, refresh: false)).to eq("CACHED")
    end

    it "downloads when refreshing and the cache is stale" do
      allow(Subscriptions).to receive(:download).and_return("FRESH")

      expect(described_class.feed_text(subscription, refresh: true)).to eq("FRESH")
    end

    it "keeps a fresh cache when refreshing" do
      File.write(path, "CACHED")
      allow(Subscriptions).to receive(:download).and_return("FRESH")

      expect(described_class.feed_text(subscription, refresh: true)).to eq("CACHED")
    end

    it "downloads a fresh cache again when forced" do
      File.write(path, "CACHED")
      allow(Subscriptions).to receive(:download).and_return("FRESH")

      expect(described_class.feed_text(subscription, refresh: true, force: true)).to eq("FRESH")
    end

    it "does not download when forced without refreshing" do
      File.write(path, "CACHED")
      allow(Subscriptions).to receive(:download).and_return("FRESH")

      expect(described_class.feed_text(subscription, refresh: false, force: true)).to eq("CACHED")
    end

    it "falls back to the cache when the download fails" do
      File.write(path, "CACHED")
      File.utime(Time.now - CACHE_MAX_AGE - 1, Time.now - CACHE_MAX_AGE - 1, path)

      expect(described_class.feed_text(subscription, refresh: true)).to eq("CACHED")
    end
  end

  describe ".sort" do
    it "puts all-day events first, then orders by start time" do
      early   = { all_day: false, start: Time.utc(2026, 1, 1, 9) }
      late    = { all_day: false, start: Time.utc(2026, 1, 1, 17) }
      all_day = { all_day: true, start: Time.utc(2026, 1, 1) }

      expect(described_class.sort([late, all_day, early])).to eq([all_day, early, late])
    end
  end

  describe ".stale?" do
    it "is true when there is no cached copy" do
      expect(described_class.stale?(path)).to be(true)
    end

    it "is true when the copy is older than the maximum age" do
      File.write(path, "")
      File.utime(Time.now - CACHE_MAX_AGE - 1, Time.now - CACHE_MAX_AGE - 1, path)

      expect(described_class.stale?(path)).to be(true)
    end

    it "is false for a recent copy" do
      File.write(path, "")

      expect(described_class.stale?(path)).to be(false)
    end
  end
end
