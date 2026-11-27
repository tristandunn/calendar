# frozen_string_literal: true

module Subscriptions
  module_function

  # Return where the downloaded feed of a subscription is cached.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription the feed belongs to.
  # @return [String] The path of the cache file.
  def cache_path(subscription)
    File.join(CACHE_DIR, "#{Digest::SHA256.hexdigest(subscription[:url])[0, 16]}.ics")
  end

  # Fetch the feed of a subscription and cache it.
  #
  # A failure is reported as a warning.
  #
  # @param subscription [Hash{Symbol => Object}] The subscription the feed belongs to.
  # @return [String] The ICS text.
  # @return [nil] When the feed cannot be downloaded.
  def download(subscription)
    url = subscription[:url].sub(/\Awebcal:/i, "https:")
    body = URI.parse(url).open(open_timeout: 10, read_timeout: 30, &:read)
    FileUtils.mkdir_p(CACHE_DIR)
    File.write(cache_path(subscription), body)
    body
  rescue StandardError => error
    warn "calendar: #{subscription[:name]}: #{error.message}"
    nil
  end

  # Read the subscriptions file, creating it with the defaults on first run.
  #
  # The entries of the local file, when there is one, follow those of the main
  # file. It is meant for private feeds and is never created or committed.
  #
  # @return [Array<Hash{Symbol => Object}>] The name, URL, color, and index of each subscription.
  def load
    write_defaults

    [CONFIG_PATH, LOCAL_CONFIG_PATH].flat_map { |path| read_entries(path) }.each_with_index.map do |entry, index|
      { name: entry["name"].to_s, url: entry["url"].to_s,
        color: entry["color"] || "#0b84ff", index: index }
    end
  end

  # Read the entries of one subscriptions file.
  #
  # An unreadable file is reported as a warning and treated as empty.
  #
  # @param path [String] The path of the file.
  # @return [Array<Hash{String => Object}>] The entries, or none when the file is missing or unreadable.
  def read_entries(path)
    if File.exist?(path)
      Array(YAML.safe_load_file(path))
    else
      []
    end
  rescue StandardError => error
    warn "calendar: cannot read #{path}: #{error.message}"
    []
  end
  private_class_method :read_entries

  # Create the subscriptions file with the defaults when it does not exist.
  #
  # @return [void]
  def write_defaults
    unless File.exist?(CONFIG_PATH)
      FileUtils.mkdir_p(File.dirname(CONFIG_PATH))
      File.write(CONFIG_PATH, DEFAULT_SUBSCRIPTIONS)
    end
  end
  private_class_method :write_defaults
end
