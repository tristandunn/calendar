# frozen_string_literal: true

# Build ICS text from a list of VEVENT bodies.
#
# @param events [Array<String>] The lines of each event, without the VEVENT wrapper.
# @return [String] The calendar.
def ics_calendar(*events)
  body = events.map { |lines| "BEGIN:VEVENT\r\n#{lines}\r\nEND:VEVENT\r\n" }.join

  "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\n#{body}END:VCALENDAR\r\n"
end
