# frozen_string_literal: true

module Events
  module_function

  # Collect the events of every subscription, grouped by date.
  #
  # The events are expanded once over a wide window so navigating months needs
  # no network.
  #
  # @param subscriptions [Array<Hash{Symbol => Object}>] The subscriptions to read.
  # @param refresh [Boolean] Whether to download feeds that are missing or stale.
  # @param force [Boolean] Whether to download every feed even when its cached copy is fresh.
  # @return [Hash{Date => Array<Hash{Symbol => Object}>}] The sorted events of each date.
  def collect(subscriptions, refresh:, force: false)
    year   = Date.today.year
    from   = Time.new(year - 2, 1, 1)
    to     = Time.new(year + 3, 1, 1)
    events = subscriptions.flat_map do |subscription|
      ics = feed_text(subscription, refresh: refresh, force: force)
      ics ? Feed.parse(subscription, ics, from, to) : []
    end

    events.group_by { |event| event[:date] }.transform_values { |list| sort(list) }
  end

  # Return whether a feed should be downloaded.
  #
  # @param path [String] The path of the cache file.
  # @param refresh [Boolean] Whether downloading is allowed.
  # @param force [Boolean] Whether a fresh cached copy is downloaded again.
  # @return [Boolean] Whether downloading is allowed and the cached copy is missing or stale, or forced.
  def download?(path, refresh, force)
    if refresh
      force || stale?(path)
    else
      false
    end
  end

  # Return the ICS text of a subscription.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription the feed belongs to.
  # @param refresh [Boolean] Whether to download the feed when it is missing or stale.
  # @param force [Boolean] Whether to download the feed even when the cached copy is fresh.
  # @return [String] The downloaded text, or the cached text.
  # @return [nil] When there is no cached copy and no download.
  def feed_text(subscription, refresh:, force: false)
    path = Subscriptions.cache_path(subscription)
    ics  = Subscriptions.download(subscription) if download?(path, refresh, force)

    ics || (File.read(path) if File.exist?(path))
  end

  # Order the events of a day.
  #
  # @param events [Array<Hash{Symbol => Object}>] The events to include.
  # @return [Array<Hash{Symbol => Object}>] The all-day events first, then the others by start time.
  def sort(events)
    events.sort_by { |event| [event[:all_day] ? 0 : 1, event[:start]] }
  end

  # Return whether a cached feed needs downloading.
  #
  # @param path [String] The path of the cache file.
  # @return [Boolean] Whether there is no cached copy, or it is older than the maximum age.
  def stale?(path)
    !File.exist?(path) || (Time.now - File.mtime(path)) > CACHE_MAX_AGE
  end
end
