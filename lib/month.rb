# frozen_string_literal: true

module Month
  module_function

  # Return the Sunday that starts the grid containing the first day of a month.
  #
  # @param date [Date] Any day in the month.
  # @return [Date] The Sunday on or before the first of the month.
  def anchor(date)
    date.beginning_of_month.beginning_of_week(:sunday)
  end

  # Return the six full weeks, 42 days, starting at an anchor.
  #
  # @param anchor [Date] The Sunday that starts the grid.
  # @return [Array<Date>] The days of the grid.
  def days(anchor)
    (anchor...(anchor + 42)).to_a
  end

  # Return the month that fills most of the visible weeks.
  #
  # A tie goes to the earlier month, since the grouping keeps the order of the
  # days and `max_by` returns the first maximum.
  #
  # @param days [Array<Date>] The days of the grid.
  # @return [Date] The first day of the month.
  def focus(days)
    days.group_by(&:beginning_of_month).max_by { |_month, dates| dates.size }.first
  end
end
