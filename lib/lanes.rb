# frozen_string_literal: true

module Lanes
  module_function

  FREE = Date.new(0).freeze

  # Give every all-day event a row that stays the same on each day it covers.
  #
  # Rows are handed out by greedily taking the lowest free one, longest events
  # first, so a multi-day event lines up from its first day to its last. An
  # unused row is `nil`, and a day has no trailing `nil` rows.
  #
  # @param days [Array<Date>] The days to lay out, in order.
  # @param events_by_date [Hash{Date => Array<Hash{Symbol => Object}>}] The events of each date.
  # @return [Hash{Date => Array<Hash{Symbol => Object}, nil>}] The all-day events of each day by row.
  def assign(days, events_by_date)
    rows = {}
    busy = []

    days.to_h do |day|
      all_day = events_by_date[day].to_a.select { |event| event[:all_day] }

      busy.map! { |last| last >= day ? last : FREE }
      longest_first(all_day, day).each { |event| place(event, rows, busy) }

      [day, row_list(all_day, rows)]
    end
  end

  # Order events so the ones that last longest are placed first.
  #
  # @param events [Array<Hash{Symbol => Object}>] The events of the day.
  # @param day [Date] The day being laid out.
  # @return [Array<Hash{Symbol => Object}>] The events, longest remaining span first.
  def longest_first(events, day)
    events.sort_by { |event| [-(event[:span].last - day).to_i, event[:title]] }
  end

  # Choose a row for an event the first time it is seen.
  #
  # @param event [Hash{Symbol => Object}] The event to place.
  # @param rows [Hash{String => Integer}] The row of each event placed so far, updated in place.
  # @param busy [Array<Date>] The last day each row is taken until, or FREE, updated in place.
  # @return [void]
  def place(event, rows, busy)
    unless rows.key?(event[:id])
      row = busy.index(FREE) || busy.size

      rows[event[:id]] = row
      busy[row]        = event[:span].last
    end
  end

  # Order the events of a day by row.
  #
  # @param all_day [Array<Hash{Symbol => Object}>] The all-day events of the day.
  # @param rows [Hash{String => Integer}] The row of each event.
  # @return [Array<Hash{Symbol => Object}, nil>] The events with nil for each unused row.
  def row_list(all_day, rows)
    list = Array.new(all_day.empty? ? 0 : all_day.map { |event| rows[event[:id]] }.max + 1)

    all_day.each { |event| list[rows[event[:id]]] = event }
    list
  end
end
