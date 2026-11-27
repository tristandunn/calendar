# frozen_string_literal: true

RSpec.describe Month do
  describe ".anchor" do
    it "is the Sunday on or before the first of the month" do
      expect(described_class.anchor(Date.new(2026, 11, 20))).to eq(Date.new(2026, 11, 1))
    end

    it "reaches back into the previous month when the first is not a Sunday" do
      expect(described_class.anchor(Date.new(2026, 10, 15))).to eq(Date.new(2026, 9, 27))
    end
  end

  describe ".days" do
    it "lists six weeks starting at the anchor" do
      days = described_class.days(Date.new(2026, 11, 1))

      expect(days).to have_attributes(size: 42, first: Date.new(2026, 11, 1), last: Date.new(2026, 12, 12))
    end
  end

  describe ".focus" do
    it "is the month with the most visible days" do
      days = described_class.days(Date.new(2026, 9, 27))

      expect(described_class.focus(days)).to eq(Date.new(2026, 10, 1))
    end

    it "goes to the earlier month on a tie" do
      tied = (Date.new(2026, 10, 25)..Date.new(2026, 10, 31)).to_a + (Date.new(2026, 11, 1)..Date.new(2026, 11, 7)).to_a

      expect(described_class.focus(tied)).to eq(Date.new(2026, 10, 1))
    end
  end
end
