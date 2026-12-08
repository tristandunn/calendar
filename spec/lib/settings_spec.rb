# frozen_string_literal: true

RSpec.describe Settings do
  include_context "with captured warnings"

  let(:directory)    { Dir.mktmpdir }
  let(:path)         { File.join(directory, "settings.yml") }
  let(:subscription) { { name: "Test", url: "https://example.com/a.ics", index: 0 } }

  before do
    stub_const("SETTINGS_PATH", path)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  describe ".load" do
    it "hides nothing and closes the sidebar without a file" do
      expect(described_class.load).to eq(hidden: [], sidebar: false)
    end

    it "reads what was saved" do
      described_class.save(hidden: ["abc"], sidebar: true)

      expect(described_class.load).to eq(hidden: ["abc"], sidebar: true)
    end

    it "uses the defaults for a file that is not a mapping" do
      File.write(path, "- one\n")

      expect(described_class.load).to eq(hidden: [], sidebar: false)
    end

    it "uses the defaults for an unreadable file" do
      File.write(path, "hidden: [unclosed")

      expect(described_class.load).to eq(hidden: [], sidebar: false)
    end

    it "warns about an unreadable file" do
      File.write(path, "hidden: [unclosed")

      described_class.load

      expect(Warning).to have_received(:warn).with(/calendar: cannot read #{Regexp.escape(path)}/, anything)
    end
  end

  describe ".save" do
    it "does not write the URL of a hidden subscription" do
      settings = described_class.load

      described_class.show(settings, subscription, false)
      described_class.save(settings)

      expect(File.read(path)).not_to include("example.com")
    end

    it "warns when the file cannot be written" do
      stub_const("SETTINGS_PATH", File.join(directory, "missing", "settings.yml"))

      described_class.save(hidden: [], sidebar: false)

      expect(Warning).to have_received(:warn).with(/calendar: cannot save settings/, anything)
    end
  end

  describe ".show" do
    let(:settings) { { hidden: [], sidebar: false } }

    it "hides a subscription" do
      expect { described_class.show(settings, subscription, false) }
        .to change { described_class.visible?(settings, subscription) }.from(true).to(false)
    end

    it "shows a hidden subscription again" do
      described_class.show(settings, subscription, false)

      expect { described_class.show(settings, subscription, true) }
        .to change { described_class.visible?(settings, subscription) }.from(false).to(true)
    end

    it "lists a subscription hidden twice only once" do
      described_class.show(settings, subscription, false)

      expect { described_class.show(settings, subscription, false) }.not_to(change { settings[:hidden].size })
    end
  end

  describe ".visible?" do
    it "follows the URL rather than the position of a subscription" do
      settings = { hidden: [], sidebar: false }

      described_class.show(settings, subscription, false)

      expect(described_class.visible?(settings, subscription.merge(index: 3))).to be(false)
    end
  end

  describe ".visible_events" do
    let(:day)      { Date.new(2026, 12, 8) }
    let(:settings) { { hidden: [], sidebar: false } }

    def other
      { name: "Other", url: "https://example.com/b.ics", index: 1 }
    end

    before do
      described_class.show(settings, other, false)
    end

    it "keeps only the events of visible subscriptions" do
      events = described_class.visible_events(settings, [subscription, other], { day => [{ feed: 0 }, { feed: 1 }] },
                                              [day])

      expect(events).to eq(day => [{ feed: 0 }])
    end

    it "has an empty list for a day without events" do
      expect(described_class.visible_events(settings, [subscription], {}, [day])).to eq(day => [])
    end
  end
end
