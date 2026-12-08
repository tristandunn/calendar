# frozen_string_literal: true

module Settings
  module_function

  # Return the identifier a subscription is saved under.
  #
  # It follows the URL, so reordering the subscriptions keeps each choice, and
  # is a digest so the URL of a private feed is not copied into another file.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription to identify.
  # @return [String] The identifier.
  def key(subscription)
    Digest::SHA256.hexdigest(subscription[:url])[0, 16]
  end

  # Read the saved settings.
  #
  # An unreadable file is reported as a warning and treated as missing.
  #
  # @return [Hash{Symbol => Object}] The identifiers of the hidden subscriptions, and whether the sidebar is open.
  def load
    saved = read

    { hidden: Array(saved["hidden"]), sidebar: saved["sidebar"] == true }
  end

  # Read the settings file.
  #
  # @return [Hash{String => Object}] The contents, or nothing when the file is missing, unreadable, or not a mapping.
  def read
    saved = File.exist?(SETTINGS_PATH) ? YAML.safe_load_file(SETTINGS_PATH) : nil

    saved.is_a?(Hash) ? saved : {}
  rescue StandardError => error
    warn "calendar: cannot read #{SETTINGS_PATH}: #{error.message}"
    {}
  end

  # Write the settings for the next run.
  #
  # A failure is reported as a warning.
  #
  # @param settings [Hash{Symbol => Object}] The settings to write.
  # @return [void]
  def save(settings)
    File.write(SETTINGS_PATH, YAML.dump(settings.transform_keys(&:to_s)))
  rescue StandardError => error
    warn "calendar: cannot save settings: #{error.message}"
  end

  # Show or hide the events of a subscription.
  #
  # @param settings [Hash{Symbol => Object}] The settings, updated in place.
  # @param subscription [Hash{Symbol => Object}] The subscription to change.
  # @param visible [Boolean] Whether its events are shown.
  # @return [void]
  def show(settings, subscription, visible)
    if visible
      settings[:hidden] -= [key(subscription)]
    else
      settings[:hidden] |= [key(subscription)]
    end
  end

  # Return whether the events of a subscription are shown.
  #
  # @param settings [Hash{Symbol => Object}] The settings to check.
  # @param subscription [Hash{Symbol => Object}] The subscription to check.
  # @return [Boolean] Whether the subscription has not been hidden.
  def visible?(settings, subscription)
    !settings[:hidden].include?(key(subscription))
  end

  # Return the events of some days without those of hidden subscriptions.
  #
  # @param settings [Hash{Symbol => Object}] The settings to apply.
  # @param subscriptions [Array<Hash{Symbol => Object}>] The subscriptions the events belong to.
  # @param events_by_date [Hash{Date => Array<Hash{Symbol => Object}>}] The events of each date.
  # @param days [Array<Date>] The days to return.
  # @return [Hash{Date => Array<Hash{Symbol => Object}>}] The shown events of each of the days.
  def visible_events(settings, subscriptions, events_by_date, days)
    feeds = subscriptions.select { |subscription| visible?(settings, subscription) }
                         .to_set { |subscription| subscription[:index] }

    days.to_h do |day|
      [day, events_by_date[day].to_a.select { |event| feeds.include?(event[:feed]) }]
    end
  end
  private_class_method :read
end
