# Calendar

A minimal calendar with read-only subscriptions.

## Features

* A month grid that scrolls a week at a time.
* A day with more events than fit shows how many more there are.
* Subscribe to any public `.ics` feed, with a color for each one.
* Show or hide each calendar from a sidebar, opened with the calendar button.
* Recurring events are expanded, and times are shown in the local time zone.
* Feeds are cached and only downloaded again after 12 hours, or when reloaded.

## Screenshots

<div align="center">
  <img src="docs/assets/screenshot.png" alt="Calendar showing a month with subscribed events." height="386" />
</div>

## Shortcuts

| Key                 | Action                          |
| ------------------- | ------------------------------- |
| Scroll              | Move a week at a time           |
| `Ctrl+R`, `Super+R` | Reload the calendars            |

The header bar has buttons for the previous month, today, the next month, and
reloading. A reload downloads every feed again, even when its cache is fresh.

## Development

Install Ruby and the GTK 4 libraries, then the dependencies.

```
bundle install
```

To run the application.

```
bundle exec ruby calendar.rb
```

Subscriptions are a list of names, URLs, and colors in `subscriptions.yml`,
which is created with a US holidays feed on the first run. Restart the
application to pick up changes. For a `webcal://` link, change the scheme
to `https://`.

```yaml
- name: US Holidays
  color: "#FF9500"
  url: https://calendar.google.com/calendar/ical/en.usa%23holiday%40group.v.calendar.google.com/public/basic.ics
```

Private subscriptions can go in `subscriptions.local.yml`, in the same format.
It's ignored by `git`, never created for you, and its entries come after those
in `subscriptions.yml`.

Which calendars are hidden, and whether the sidebar is open, are saved in
`settings.yml`.

All downloaded feeds are cached in `cache/`.

If you're making changes, be sure to write and run the tests.

```
bin/rspec
```

Before pushing changes, check the code.

```
bin/rubocop
bin/yard-lint .
```

Or you can run the linting and the tests with coverage with a single command.

```
bin/ci
```

## License

Calendar uses the MIT license. See [LICENSE](LICENSE) for more details.
