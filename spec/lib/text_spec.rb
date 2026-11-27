# frozen_string_literal: true

RSpec.describe Text do
  describe ".short_time" do
    it "drops the minutes on the hour" do
      expect(described_class.short_time(Time.new(2026, 11, 20, 15, 0))).to eq("3 PM")
    end

    it "keeps the minutes otherwise" do
      expect(described_class.short_time(Time.new(2026, 11, 20, 9, 5))).to eq("9:05 AM")
    end
  end
end
