# frozen_string_literal: true

RSpec.describe Subscriptions do
  include_context "with captured warnings"

  let(:cache)     { File.join(directory, "cache") }
  let(:config)    { File.join(directory, "subscriptions.yml") }
  let(:directory) { Dir.mktmpdir }

  def local
    File.join(directory, "subscriptions.local.yml")
  end

  before do
    stub_const("CONFIG_PATH", config)
    stub_const("LOCAL_CONFIG_PATH", local)
    stub_const("CACHE_DIR", cache)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  describe ".cache_path" do
    it "is a file in the cache directory named after the URL" do
      path = described_class.cache_path(url: "https://example.com/a.ics")

      expect(path).to eq(File.join(cache, "#{Digest::SHA256.hexdigest("https://example.com/a.ics")[0, 16]}.ics"))
    end
  end

  describe ".download" do
    let(:subscription) { { name: "Test", url: "webcal://example.com/a.ics" } }
    let(:uri)          { instance_double(URI::HTTPS) }

    before do
      allow(URI).to receive(:parse).with("https://example.com/a.ics").and_return(uri)
      allow(uri).to receive(:open).and_return("BODY")
    end

    it "returns the feed fetched over https for a webcal URL" do
      expect(described_class.download(subscription)).to eq("BODY")
    end

    it "caches the feed" do
      described_class.download(subscription)

      expect(File.read(described_class.cache_path(subscription))).to eq("BODY")
    end

    it "returns nil when the download fails" do
      allow(uri).to receive(:open).and_raise(SocketError, "no network")

      expect(described_class.download(subscription)).to be_nil
    end

    it "warns when the download fails" do
      allow(uri).to receive(:open).and_raise(SocketError, "no network")

      described_class.download(subscription)

      expect(Warning).to have_received(:warn).with("calendar: Test: no network\n", anything)
    end
  end

  describe ".load" do
    it "creates the file with the defaults when it is missing" do
      expect { described_class.load }.to change { File.exist?(config) }.from(false).to(true)
    end

    it "reads the defaults on first run" do
      expect(described_class.load).to match([a_hash_including(name: "US Holidays", color: "#ff9500", index: 0)])
    end

    context "with entries" do
      before do
        File.write(config, <<~YAML)
          - name: One
            url: https://example.com/1.ics
          - name: Two
            url: https://example.com/2.ics
            color: "#123456"
        YAML
      end

      it "reads each entry with its index" do
        expect(described_class.load.map { |entry| entry.values_at(:name, :url, :index) }).to eq(
          [["One", "https://example.com/1.ics", 0], ["Two", "https://example.com/2.ics", 1]]
        )
      end

      it "uses a default color unless the entry has one" do
        expect(described_class.load.map { |entry| entry[:color] }).to eq(["#0b84ff", "#123456"])
      end
    end

    context "with a local file" do
      before do
        File.write(config, "- name: One\n  url: https://example.com/1.ics\n")
      end

      it "reads its entries after those of the main file, continuing the index" do
        File.write(local, "- name: Private\n  url: https://example.com/p.ics\n")

        expect(described_class.load.map { |entry| entry.values_at(:name, :index) }).to eq([["One", 0], ["Private", 1]])
      end

      it "does not create the local file" do
        expect { described_class.load }.not_to(change { File.exist?(local) })
      end

      it "keeps the main file's entries when the local file is unreadable" do
        File.write(local, "- [unclosed")

        expect(described_class.load.map { |entry| entry[:name] }).to eq(["One"])
      end

      it "warns about an unreadable local file" do
        File.write(local, "- [unclosed")

        described_class.load

        expect(Warning).to have_received(:warn).with(/calendar: cannot read #{Regexp.escape(local)}/, anything)
      end
    end

    it "keeps a file that already exists" do
      File.write(config, "[]")

      expect { described_class.load }.not_to(change { File.read(config) })
    end

    it "is empty for an unreadable file" do
      File.write(config, "- [unclosed")

      expect(described_class.load).to eq([])
    end

    it "warns about an unreadable file" do
      File.write(config, "- [unclosed")

      described_class.load

      expect(Warning).to have_received(:warn).with(/calendar: cannot read #{Regexp.escape(config)}/, anything)
    end
  end
end
