# frozen_string_literal: true

# Kept beside the script rather than under ~/.config and ~/.cache for now.
ROOT_DIR = File.expand_path("..", __dir__)
CONFIG_PATH = File.join(ROOT_DIR, "subscriptions.yml")
LOCAL_CONFIG_PATH = File.join(ROOT_DIR, "subscriptions.local.yml") # private feeds, not committed
SETTINGS_PATH = File.join(ROOT_DIR, "settings.yml") # what is shown, written by the app
CACHE_DIR = File.join(ROOT_DIR, "cache")
CACHE_MAX_AGE = 12 * 60 * 60 # refetch a feed at most twice a day

DEFAULT_SUBSCRIPTIONS = <<~YAML
  # One entry per calendar subscription; restart the app to pick up changes.
  # Any public .ics URL works. For a webcal:// link, change the scheme to https://.
  - name: US Holidays
    color: "#ff9500"
    url: https://calendar.google.com/calendar/ical/en.usa%23holiday%40group.v.calendar.google.com/public/basic.ics
YAML
