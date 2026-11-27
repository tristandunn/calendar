# frozen_string_literal: true

module Feed
  module_function

  # Return the days an occurrence covers.
  #
  # The times carry a zone offset, but `to_date` reports the UTC day, so they
  # are converted with `localtime` first. Otherwise events near midnight land
  # on the wrong day.
  #
  # @param occurrence [Icalendar::Recurrence::Occurrence] The occurrence whose times to use.
  # @param all_day [Boolean] Whether the event lasts all day, which makes the end exclusive.
  # @return [Range<Date>] The first through last day.
  def dates(occurrence, all_day)
    first = occurrence.start_time.localtime.to_date
    last  = occurrence.end_time ? occurrence.end_time.localtime.to_date : first
    last -= 1 if all_day

    first..[first, last].max
  end

  # Return one event per day an occurrence covers.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription the event belongs to.
  # @param event [Icalendar::Event] The event whose details to use.
  # @param occurrence [Icalendar::Recurrence::Occurrence] The occurrence whose times to use.
  # @return [Array<Hash{Symbol => Object}>] The events.
  def days(subscription, event, occurrence)
    all_day = event.dtstart.is_a?(Icalendar::Values::Date)
    title   = summary(event)
    start   = occurrence.start_time.localtime
    span    = dates(occurrence, all_day)
    id      = [subscription[:index], event.uid, title, start.to_i].join(":")

    span.map do |date|
      { date: date, title: title, all_day: all_day, color: subscription[:color],
        feed: subscription[:index], start: start, id: id, span: span }
    end
  end

  # Expand a feed into one event per day each occurrence covers.
  #
  # A failure is reported as a warning.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription the feed belongs to.
  # @param ics [String] The ICS text.
  # @param from [Time] The start of the window to expand.
  # @param to [Time] The end of the window to expand.
  # @return [Array<Hash{Symbol => Object}>] The events, or none when the feed cannot be parsed.
  def parse(subscription, ics, from, to)
    Icalendar::Calendar.parse(ics).flat_map(&:events).flat_map do |event|
      event.occurrences_between(from, to).flat_map do |occurrence|
        days(subscription, event, occurrence)
      end
    end
  rescue StandardError => error
    warn "calendar: #{subscription[:name]}: #{error.message}"
    []
  end

  # Return the summary of an event.
  #
  # @param event [Icalendar::Event] The event whose details to use.
  # @return [String] The summary, or a placeholder when it is blank.
  def summary(event)
    summary = event.summary.to_s

    if summary.empty?
      "(No title)"
    else
      summary
    end
  end
end
