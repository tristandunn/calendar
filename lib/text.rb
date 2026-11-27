# frozen_string_literal: true

module Text
  module_function

  # Format the time of day without a leading zero.
  #
  # @param time [Time] The time to format.
  # @return [String] The hour alone on the hour, such as "3 PM", and the hour and minute otherwise.
  def short_time(time)
    if time.min.zero?
      time.strftime("%-l %p")
    else
      time.strftime("%-l:%M %p")
    end
  end
end
