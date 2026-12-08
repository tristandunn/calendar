#!/usr/bin/env ruby

# frozen_string_literal: true

# A minimal month calendar styled after Calendar.app on macOS, with read-only
# ICS calendar subscriptions. Feeds are listed in subscriptions.yml next to this
# script, which is created with a US holidays feed on first run.

require "bundler/setup"

require "digest"
require "fileutils"
require "gtk4"
require "open-uri"
require "yaml"

require "active_support/core_ext/date"
require "active_support/core_ext/time/calculations"
require "icalendar"
require "icalendar/recurrence"

%w(config month text subscriptions settings feed events lanes).each do |name|
  require_relative "lib/#{name}"
end

EVENTS_PER_CELL = 3
HEADER_PADDING = 8
SIDEBAR_WIDTH = 220
WEEKDAYS = %w(SUN MON TUE WED THU FRI SAT).freeze

# Date => [event hash], replaced wholesale once feeds finish loading.
EVENTS_BY_DATE = Hash.new(nil)

CSS = <<~STYLE
  headerbar {
    background: linear-gradient(to bottom, #fcfcfd, #eff0f2);
    border-bottom: 1px solid #cfcfd4;
    box-shadow: none;
    min-height: 52px;
    padding: 0 8px;
  }
  .title {
    font-size: 22px;
    font-weight: bold;
    color: #1d1d1f;
    padding-left: 6px;
  }

  /* macOS-style segmented control: white pills, hairline border, joined edges. */
  .nav button {
    background: #ffffff;
    border: 1px solid #c9c9cf;
    border-radius: 0;
    box-shadow: 0 1px 1px rgba(0, 0, 0, 0.04);
    color: #3a3a3c;
    font-size: 14px;
    min-height: 24px;
    padding: 2px 13px 2px 13px;
    text-shadow: none;
  }
  .nav button:hover { background: #f4f4f6; }
  .nav button:active { background: #e4e4e9; }
  .nav button:first-child { border-radius: 6px 0 0 6px; }
  .nav button:last-child { border-radius: 0 6px 6px 0; }
  .nav button:only-child { border-radius: 6px; }
  .nav button.refresh image { -gtk-icon-size: 12px; }
  .nav button:not(:first-child) { border-left-width: 0; }
  .nav button.chevron {
    min-width: 22px;
    padding: 0 8px 0 8px;
  }
  .nav button.chevron image { -gtk-icon-size: 12px; }
  .nav button.calendars image { -gtk-icon-size: 16px; }
  .nav button.calendars:checked { background: #dcdce1; }

  .sidebar {
    background-color: #f2f2f4;
    border-right: 1px solid #d3d3d8;
  }
  .sidebar-heading {
    color: #86868b;
    font-size: 14px;
    font-weight: bold;
    padding: 14px 16px 6px 16px;
  }
  .sidebar checkbutton {
    color: #1d1d1f;
    font-size: 16px;
    padding: 6px 16px 6px 16px;
  }
  .sidebar check {
    -gtk-icon-size: 14px;
    background-image: none;
    border-radius: 4px;
    border-style: solid;
    border-width: 1px;
    box-shadow: none;
    margin-right: 8px;
    min-height: 14px;
    min-width: 14px;
    padding: 0;
  }
  .sidebar check:checked { color: #ffffff; }

  .weekdays { background-color: #fafafa; }
  .weekday {
    background-color: #fafafa;
    color: #86868b;
    font-size: 12px;
    font-weight: bold;
    padding: 5px 7px 5px 7px;
  }

  /* The right hairline is a background image so a multi-day bar paints over it. */
  .month { border-top: 1px solid #d3d3d8; }
  .cell {
    background-color: #ffffff;
    background-image: linear-gradient(#d3d3d8, #d3d3d8);
    background-position: right top;
    background-repeat: no-repeat;
    background-size: 1px 100%;
    border-bottom: 1px solid #d3d3d8;
    padding: 3px 0 3px 0;
  }
  .cell.weekend { background-color: #f5f5f7; }

  /* Fixed square box so the today pill is a circle at one or two digits. */
  .daynum {
    color: #1d1d1f;
    font-size: 18px;
    min-width: 28px;
    min-height: 28px;
    margin: 0 4px 4px 0;
    padding: 2px;
  }
  .other .daynum { color: #b8b8bd; }
  .daynum.today {
    background-color: #ff3b30;
    color: #ffffff;
    font-weight: bold;
    border-radius: 16px;
  }

  .event {
    font-size: 14px;
    padding: 3px 10px 3px 10px;
    margin: 0 4px 0 4px;
    border-radius: 10px;
  }
  /* A multi-day event runs flat and flush into the neighboring days. */
  .event.continues-before {
    border-top-left-radius: 0;
    border-bottom-left-radius: 0;
    margin-left: 0;
  }
  .event.continues-after {
    border-top-right-radius: 0;
    border-bottom-right-radius: 0;
    margin-right: -1px;
  }
  .event.allday { color: #ffffff; font-weight: bold; }
  .event.timed { padding: 2px 2px 2px 4px; }
  .dot {
    border-radius: 4px;
    min-height: 8px;
    min-width: 8px;
  }
  .more { color: #86868b; font-size: 12px; padding-left: 12px; }
STYLE

# Add or remove a CSS class depending on a flag.
#
# @param widget [Gtk::Widget] The widget to style.
# @param name [String] The CSS class.
# @param enabled [Boolean] Whether the widget has the class.
# @return [void]
def toggle_class(widget, name, enabled)
  if enabled
    widget.add_css_class(name)
  else
    widget.remove_css_class(name)
  end
end

# Build the CSS rules per feed that color its events and its checkbox.
#
# @param subscriptions [Array<Hash{Symbol => Object}>] The subscriptions to read.
# @return [String] The rules, one per line.
def feed_css(subscriptions)
  subscriptions.map do |subscription|
    feed  = "feed-#{subscription[:index]}"
    check = ".sidebar checkbutton.#{feed} check"

    ".event.allday.#{feed}, .dot.#{feed}, #{check}:checked { background-color: #{subscription[:color]}; }\n" \
      "#{check} { border-color: #{subscription[:color]}; }"
  end.join("\n")
end

# Load CSS into a provider across GTK binding versions.
#
# @param provider [Gtk::CssProvider] The provider to load into.
# @param css [String] The stylesheet.
# @return [void]
def load_css(provider, css)
  provider.load(data: css)
rescue NoMethodError, ArgumentError
  provider.load_from_data(css)
end

# Apply the app stylesheet and the feed colors to the default display.
#
# @param subscriptions [Array<Hash{Symbol => Object}>] The subscriptions to read.
# @return [void]
def install_css(subscriptions)
  provider = Gtk::CssProvider.new

  load_css(provider, "#{CSS}\n#{feed_css(subscriptions)}\n")

  Gtk::StyleContext.add_provider_for_display(
    Gdk::Display.default, provider, Gtk::StyleProvider::PRIORITY_APPLICATION
  )
end

# Build an empty, ellipsized event label.
#
# @return [Gtk::Label] The label.
def base_label
  label = Gtk::Label.new(nil)
  label.xalign = 0
  label.ellipsize = :end
  label.max_width_chars = 6 # keep long titles from widening the grid
  label.add_css_class("event")
  label
end

# Style a label as a colored all-day pill.
#
# A multi-day event is flat where it joins the next or previous day, and shows
# its title on its first day and again at the start of each week.
#
# @param label [Gtk::Label] The label to style.
# @param event [Hash{Symbol => Object}] The event whose details to use.
# @param day [Date] The day the label is drawn in.
# @return [void]
def style_all_day(label, event, day)
  label.add_css_class("allday")
  label.add_css_class("feed-#{event[:feed]}")
  toggle_class(label, "continues-before", day != event[:span].first)
  toggle_class(label, "continues-after", day != event[:span].last)

  # A no-break space keeps the bar as tall as a titled one.
  label.text = title_shown?(event, day) ? event[:title] : "\u00a0"
end

# Return whether a day of an all-day event shows its title.
#
# @param event [Hash{Symbol => Object}] The event to check.
# @param day [Date] The day the label is drawn in.
# @return [Boolean] Whether it is the first day of the event or the first day of a week.
def title_shown?(event, day)
  day == event[:span].first || day.sunday?
end

# Build a box with a dot in the color of the feed, followed by a label with the
# start time and title.
#
# @param event [Hash{Symbol => Object}] The event whose details to use.
# @return [Gtk::Box] The box.
def timed_label(event)
  box = Gtk::Box.new(:horizontal, 4)
  box.add_css_class("event")
  box.add_css_class("timed")
  box.append(timed_dot(event))
  box.append(timed_title(event))
  box
end

# Build the dot in the color of the feed of a timed event.
#
# @param event [Hash{Symbol => Object}] The event whose details to use.
# @return [Gtk::Box] The dot.
def timed_dot(event)
  dot = Gtk::Box.new(:horizontal, 0)
  dot.add_css_class("dot")
  dot.add_css_class("feed-#{event[:feed]}")
  dot.valign = :center
  dot
end

# Build the label with the start time and title of a timed event.
#
# @param event [Hash{Symbol => Object}] The event whose details to use.
# @return [Gtk::Label] The label.
def timed_title(event)
  label = Gtk::Label.new("#{Text.short_time(event[:start])} #{event[:title]}")
  label.xalign = 0
  label.hexpand = true # fill the box, since 6 characters is only the natural width
  label.ellipsize = :end
  label.max_width_chars = 6 # keep long titles from widening the grid
  label
end

# Build the widget of an event inside a day cell.
#
# @param event [Hash{Symbol => Object}] The event whose details to use.
# @param day [Date] The day the widget is drawn in.
# @return [Gtk::Widget] The label of an all-day event, or the box of a timed one.
def event_label(event, day)
  if event[:all_day]
    label = base_label

    style_all_day(label, event, day)
    label
  else
    timed_label(event)
  end
end

# Build an invisible label that holds the row of an all-day event that is not
# on this day.
#
# @return [Gtk::Label] The label.
def spacer_label
  label = base_label

  label.text = "\u00a0"
  label.add_css_class("spacer")
  label
end

# Build the label shown when a day has more events than fit.
#
# @param count [Integer] The number of events that do not fit.
# @return [Gtk::Label] The label, such as "2 more".
def more_label(count)
  more = Gtk::Label.new("#{count} more")
  more.xalign = 0
  more.add_css_class("more")
  more
end

# Build the labels of a day, with the all-day events in their rows followed by
# the timed events.
#
# @param lanes [Array<Hash{Symbol => Object}, nil>] The all-day events by row, nil for an empty row.
# @param events [Array<Hash{Symbol => Object}>] The events of the day.
# @param day [Date] The day being drawn.
# @return [Array<Array<Object>>] Each event, or `nil` for a spacer, with its widget.
def day_rows(lanes, events, day)
  all_day = lanes.map { |event| [event, (event ? event_label(event, day) : spacer_label)] }
  timed   = events.reject { |event| event[:all_day] }.map { |event| [event, event_label(event, day)] }

  all_day + timed
end

# Replace the events of a day cell, collapsing the extras into a "more" label.
#
# @param box [Gtk::Box] The events box of the cell.
# @param lanes [Array<Hash{Symbol => Object}, nil>] The all-day events by row, nil for an empty row.
# @param events [Array<Hash{Symbol => Object}>] The events of the day.
# @param day [Date] The day being drawn.
# @return [void]
def fill_events(box, lanes, events, day)
  while (child = box.first_child)
    box.remove(child)
  end

  rows = day_rows(lanes, events, day)

  rows.first(EVENTS_PER_CELL).map(&:last).each { |label| box.append(label) }

  hidden = rows.drop(EVENTS_PER_CELL).count(&:first)

  if hidden.positive?
    box.append(more_label(hidden))
  end
end

# Build the month and year heading of the header bar.
#
# @return [Gtk::Label] The label.
def build_title
  title = Gtk::Label.new("")
  title.add_css_class("title")
  title
end

# Build the previous, today, and next buttons.
#
# @return [Hash{Symbol => Gtk::Button}] The buttons by name.
def build_buttons
  { previous: Gtk::Button.new(icon_name: "go-previous-symbolic"), today: Gtk::Button.new(label: "Today"),
    next: Gtk::Button.new(icon_name: "go-next-symbolic") }
end

# Build the segmented control that holds the buttons.
#
# @param buttons [Hash{Symbol => Gtk::Button}] The buttons by name.
# @return [Gtk::Box] The control.
def build_nav(buttons)
  nav = Gtk::Box.new(:horizontal, 0)
  nav.add_css_class("nav")
  nav.valign = :center
  buttons.each_value { |button| nav.append(button) }
  buttons[:previous].add_css_class("chevron")
  buttons[:next].add_css_class("chevron")
  nav
end

# Build the control with the button that reloads the calendars.
#
# @return [Gtk::Box] The control, styled like the navigation.
def build_refresh
  button = Gtk::Button.new(icon_name: "view-refresh-symbolic")
  button.tooltip_text = "Reload Calendars (Ctrl+R)"
  button.add_css_class("refresh")

  control = Gtk::Box.new(:horizontal, 0)
  control.add_css_class("nav")
  control.valign = :center
  control.margin_end = 8
  control.append(button)
  control
end

# Build the button that opens and closes the sidebar.
#
# @param open [Boolean] Whether the sidebar starts open.
# @return [Gtk::ToggleButton] The button, which keeps to the right of its control.
def sidebar_button(open)
  button = Gtk::ToggleButton.new
  button.icon_name = "x-office-calendar-symbolic"
  button.tooltip_text = "Show or Hide Calendars"
  button.active = open
  button.add_css_class("calendars")
  button.halign = :end
  button.hexpand = true
  button
end

# Build the control with the button that opens and closes the sidebar.
#
# @param open [Boolean] Whether the sidebar starts open.
# @return [Gtk::Box] The control, styled like the navigation.
def build_sidebar_toggle(open)
  control = Gtk::Box.new(:horizontal, 0)
  control.add_css_class("nav")
  control.valign = :center
  control.hexpand = false
  control.append(sidebar_button(open))
  align_sidebar_toggle(control, open)
  control
end

# Widen the sidebar control while the sidebar is open, which moves its button to
# the right edge of the sidebar.
#
# The button is inset from that edge as far as the header bar pads its contents.
#
# @param control [Gtk::Box] The sidebar control.
# @param open [Boolean] Whether the sidebar is open.
# @return [void]
def align_sidebar_toggle(control, open)
  control.set_size_request(open ? SIDEBAR_WIDTH - (HEADER_PADDING * 2) : -1, -1)
end

# Build the header bar that holds the title and navigation.
#
# @param toggle [Gtk::Box] The sidebar control.
# @param title [Gtk::Label] The heading.
# @param nav [Gtk::Box] The navigation.
# @param refresh [Gtk::Box] The refresh control.
# @return [Gtk::HeaderBar] The header bar.
def build_headerbar(toggle, title, nav, refresh)
  headerbar = Gtk::HeaderBar.new
  headerbar.title_widget = Gtk::Label.new("")
  headerbar.decoration_layout = ":close"
  headerbar.pack_start(toggle)
  headerbar.pack_start(title)
  headerbar.pack_end(nav)
  headerbar.pack_end(refresh)
  headerbar
end

# Build the label of one weekday above the grid.
#
# @param name [String] The weekday abbreviation.
# @return [Gtk::Label] The label.
def weekday_label(name)
  label = Gtk::Label.new(name)
  label.add_css_class("weekday")
  label.xalign = 1.0
  label
end

# Build the row of weekday names above the grid.
#
# @return [Gtk::Grid] The row.
def build_weekdays
  weekdays = Gtk::Grid.new
  weekdays.column_homogeneous = true
  weekdays.add_css_class("weekdays")
  WEEKDAYS.each_with_index { |name, column| weekdays.attach(weekday_label(name), column, 0, 1, 1) }
  weekdays
end

# Build the empty month grid.
#
# @return [Gtk::Grid] The grid.
def build_grid
  grid = Gtk::Grid.new
  grid.column_homogeneous = true
  grid.row_homogeneous = true
  grid.vexpand = true
  grid.add_css_class("month")
  grid
end

# Build the day number label of a cell.
#
# @return [Gtk::Label] The label.
def day_number
  number = Gtk::Label.new("")
  number.add_css_class("daynum")
  number.halign = :end
  number
end

# Build one day cell.
#
# @param index [Integer] The position in the grid, which decides whether it is a weekend.
# @return [Array<Gtk::Widget>] The cell, its day number label, and its events box.
def build_cell(index)
  cell = Gtk::Box.new(:vertical, 0)
  cell.add_css_class("cell")
  cell.add_css_class("weekend") if [0, 6].include?(index % 7)

  number = day_number

  cell.append(number)

  events_box = Gtk::Box.new(:vertical, 1)

  cell.append(events_box)

  [cell, number, events_box]
end

# Fill the grid with 42 day cells.
#
# @param grid [Gtk::Grid] The grid to attach the cells to.
# @return [Array<Array<Gtk::Widget>>] The cell, day number label, and events box of each cell.
def build_cells(grid)
  Array.new(42) do |index|
    parts = build_cell(index)

    grid.attach(parts.first, index % 7, index / 7, 1, 1)
    parts
  end
end

# Build the markup of the header title.
#
# @param month [Date] The first day of the focused month.
# @return [String] The month name and year.
def month_title(month)
  format(
    "%<month>s <span foreground='#86868b'>%<year>d</span>",
    month: month.strftime("%B"),
    year:  month.year
  )
end

# Build the checkbox of one calendar, labelled with its name.
#
# @param subscription [Hash{Symbol => Object}] The subscription the checkbox is for.
# @return [Gtk::CheckButton] The checkbox.
def named_check(subscription)
  name = Gtk::Label.new(subscription[:name])
  name.xalign = 0
  name.ellipsize = :end

  check = Gtk::CheckButton.new
  check.child = name
  check.add_css_class("feed-#{subscription[:index]}")
  check
end

# Build the checkbox that shows or hides one calendar.
#
# @param subscription [Hash{Symbol => Object}] The subscription the checkbox controls.
# @param settings [Hash{Symbol => Object}] The saved settings, updated in place.
# @param redraw [Proc] Called after a calendar is shown or hidden.
# @return [Gtk::CheckButton] The checkbox.
def calendar_check(subscription, settings, redraw)
  check = named_check(subscription)
  check.active = Settings.visible?(settings, subscription)
  check.signal_connect("toggled") do
    Settings.show(settings, subscription, check.active?)
    Settings.save(settings)
    redraw.call
  end
  check
end

# Build the list of calendar checkboxes.
#
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @param redraw [Proc] Called after a calendar is shown or hidden.
# @return [Gtk::Box] The list under its heading.
def calendar_list(source, redraw)
  heading = Gtk::Label.new("Calendars")
  heading.xalign = 0
  heading.add_css_class("sidebar-heading")

  list = Gtk::Box.new(:vertical, 2)
  list.append(heading)
  source[:subscriptions].each do |subscription|
    list.append(calendar_check(subscription, source[:settings], redraw))
  end
  list
end

# Build the scrollable sidebar.
#
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @param redraw [Proc] Called after a calendar is shown or hidden.
# @return [Gtk::ScrolledWindow] The sidebar, hidden unless it was left open.
def build_sidebar(source, redraw)
  sidebar = Gtk::ScrolledWindow.new
  sidebar.set_policy(:never, :automatic)
  sidebar.set_size_request(SIDEBAR_WIDTH, -1)
  sidebar.hexpand = false
  sidebar.add_css_class("sidebar")
  sidebar.child = calendar_list(source, redraw)
  sidebar.visible = source[:settings][:sidebar]
  sidebar
end

# Open and close the sidebar with its button, and remember which it is.
#
# @param button [Gtk::ToggleButton] The sidebar button.
# @param sidebar [Gtk::Widget] The widget the button shows and hides.
# @param settings [Hash{Symbol => Object}] The saved settings, updated in place.
# @return [void]
def connect_sidebar(button, sidebar, settings)
  # A workaround for the button doing nothing on some launches. Holding Ruby
  # references to the button and sidebar stops it, though why is not known.
  (@kept ||= []).push(button, sidebar)

  button.signal_connect("toggled") do
    sidebar.visible = button.active?
    align_sidebar_toggle(button.parent, button.active?)
    settings[:sidebar] = button.active?
    Settings.save(settings)
  end
end

# Update the day number, styling, and events of one cell.
#
# @param widgets [Array<Gtk::Widget>] The cell, its day number label, and its events box.
# @param day [Date] The day to show.
# @param month [Date] The first day of the focused month.
# @param lanes [Array<Hash{Symbol => Object}, nil>] The all-day events of the day by row.
# @param events [Array<Hash{Symbol => Object}>] The events of the day.
# @return [void]
def render_cell(widgets, day, month, lanes, events)
  cell, number, events_box = widgets
  number.text = day.day.to_s
  toggle_class(cell, "other", day.month != month.month)
  toggle_class(number, "today", day == Date.today)
  fill_events(events_box, lanes, events, day)
end

# Redraw the title and every cell for the current anchor.
#
# @param view [Hash{Symbol => Object}] The anchor and scroll state.
# @param title [Gtk::Label] The heading.
# @param cells [Array<Array<Gtk::Widget>>] The cells to draw into.
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @return [void]
def render_month(view, title, cells, source)
  days  = Month.days(view[:anchor])
  month = Month.focus(days)

  title.markup = month_title(month)
  events = Settings.visible_events(source[:settings], source[:subscriptions], EVENTS_BY_DATE, days)
  lanes  = Lanes.assign(days, events)

  days.each_with_index { |day, index| render_cell(cells[index], day, month, lanes[day], events[day]) }
end

# Move the anchor to the grid of the month before or after the focused one.
#
# @param view [Hash{Symbol => Object}] The anchor and scroll state.
# @param offset [Integer] The months to move, negative for earlier.
# @return [void]
def step_month(view, offset)
  view[:anchor] = Month.anchor(Month.focus(Month.days(view[:anchor])) >> offset)
end

# Connect the buttons to the view.
#
# @param buttons [Hash{Symbol => Gtk::Button}] The buttons by name.
# @param view [Hash{Symbol => Object}] The anchor and scroll state.
# @param render [Proc] The redraw.
# @return [void]
def connect_nav(buttons, view, render)
  { previous: -> { step_month(view, -1) }, next: -> { step_month(view, 1) },
    today: -> { view[:anchor] = Month.anchor(Date.today) } }.each do |name, action|
    buttons[name].signal_connect("clicked") do
      action.call
      render.call
    end
  end
end

# Accumulate a scroll delta into whole weeks.
#
# @param view [Hash{Symbol => Object}] The anchor and scroll state.
# @param delta [Float] The vertical scroll delta.
# @return [Integer] The whole weeks the delta completes.
def scroll_weeks(view, delta)
  # Rounded, or summing deltas like 0.1 drifts and swallows a whole week.
  view[:scrolled] = (view[:scrolled] + delta).round(6)
  weeks = view[:scrolled].truncate

  view[:scrolled] = (view[:scrolled] - weeks).round(6)
  weeks
end

# Build the controller that scrolls the grid a week at a time, like iCal.
#
# @param view [Hash{Symbol => Object}] The anchor and scroll state.
# @param render [Proc] The redraw.
# @return [Gtk::EventControllerScroll] The controller.
def build_scroll(view, render)
  scroll = Gtk::EventControllerScroll.new(:vertical)

  scroll.signal_connect("scroll") do |_controller, _dx, dy|
    weeks = scroll_weeks(view, dy)

    unless weeks.zero?
      view[:anchor] += weeks * 7
      render.call
    end

    true # handled
  end

  scroll
end

# Connect navigation and scrolling to a redraw, and draw once.
#
# @param box [Gtk::Box] The box that receives the scroll controller.
# @param title [Gtk::Label] The heading.
# @param cells [Array<Array<Gtk::Widget>>] The cells to draw into.
# @param buttons [Hash{Symbol => Gtk::Button}] The buttons by name.
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @return [Proc] The redraw.
def build_render(box, title, cells, buttons, source)
  # Kept in a hash rather than plain locals: the handlers only write it and
  # the render lambda only reads it, which reads as a dead store to RuboCop's
  # Lint/UselessAssignment, whose autocorrect deletes the write.
  view = { anchor: Month.anchor(Date.today), scrolled: 0.0 }
  render = -> { render_month(view, title, cells, source) }

  connect_nav(buttons, view, render)
  box.add_controller(build_scroll(view, render))
  render.call
  render
end

# Build the column with the weekday row above the month grid.
#
# @param grid [Gtk::Grid] The month grid.
# @return [Gtk::Box] The column.
def build_month_column(grid)
  box = Gtk::Box.new(:vertical, 0)
  box.hexpand = true
  box.append(build_weekdays)
  box.append(grid)
  box
end

# Build the sidebar, weekday row, and month grid, and set them as the child of
# the window.
#
# @param window [Gtk::ApplicationWindow] The window to add the content to.
# @param title [Gtk::Label] The heading.
# @param buttons [Hash{Symbol => Gtk::Button}] The buttons by name.
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @return [Array<Object>] The redraw and the sidebar.
def build_body(window, title, buttons, source)
  grid    = build_grid
  box     = build_month_column(grid)
  redraw  = build_render(box, title, build_cells(grid), buttons, source)
  sidebar = build_sidebar(source, redraw)

  window.child = Gtk::Box.new(:horizontal, 0)
  window.child.append(sidebar)
  window.child.append(box)

  [redraw, sidebar]
end

# Build the empty main window.
#
# @param application [Gtk::Application] The application that owns the window.
# @return [Gtk::ApplicationWindow] The window.
def base_window(application)
  window = Gtk::ApplicationWindow.new(application)
  window.title = "Calendar"
  window.set_default_size(820, 680)
  window
end

# Build the main window.
#
# @param application [Gtk::Application] The application that owns the window.
# @param source [Hash{Symbol => Object}] The subscriptions and settings.
# @return [Array<Object>] The window, its redraw, and its refresh button.
def build_window(application, source)
  window  = base_window(application)
  title   = build_title
  buttons = build_buttons
  refresh = build_refresh
  toggle  = build_sidebar_toggle(source[:settings][:sidebar])

  window.titlebar = build_headerbar(toggle, title, build_nav(buttons), refresh)
  redraw, sidebar = build_body(window, title, buttons, source)
  connect_sidebar(toggle.first_child, sidebar, source[:settings])

  [window, redraw, refresh.first_child]
end

# Download the feeds again off the main loop and redraw when they are loaded.
#
# Nothing happens while an earlier reload is still running.
#
# @param loader [Hash{Symbol => Object}] The subscriptions, redraw, refresh button, and running flag.
# @param force [Boolean] Whether to download every feed, even when its cached copy is fresh.
# @return [void]
def reload_feeds(loader, force:)
  unless loader[:running]
    loader[:running] = true
    loader[:button].sensitive = false

    Thread.new { finish_later(loader, collect_reloaded(loader, force)) }
  end
end

# Show the reloaded events on the main loop once it is idle.
#
# @param loader [Hash{Symbol => Object}] The subscriptions, redraw, refresh button, and running flag.
# @param events [Hash{Date => Array<Hash{Symbol => Object}>}] The reloaded events.
# @return [void]
def finish_later(loader, events)
  GLib::Idle.add do
    finish_reload(loader, events)
    false # one-shot
  end
end

# Collect the events of every subscription, downloading the feeds again.
#
# A failure is reported as a warning so the reload still finishes, which keeps
# the refresh button from staying disabled.
#
# @param loader [Hash{Symbol => Object}] The subscriptions, redraw, refresh button, and running flag.
# @param force [Boolean] Whether to download every feed, even when its cached copy is fresh.
# @return [Hash{Date => Array<Hash{Symbol => Object}>}] The events, or the current ones after a failure.
def collect_reloaded(loader, force)
  Events.collect(loader[:subscriptions], refresh: true, force: force)
rescue StandardError => error
  warn "calendar: #{error.message}"
  EVENTS_BY_DATE
end

# Show the reloaded events on the main loop.
#
# @param loader [Hash{Symbol => Object}] The subscriptions, redraw, refresh button, and running flag.
# @param events [Hash{Date => Array<Hash{Symbol => Object}>}] The reloaded events.
# @return [void]
def finish_reload(loader, events)
  EVENTS_BY_DATE.replace(events)
  loader[:redraw].call
  loader[:running] = false
  loader[:button].sensitive = true
end

# Return whether a key press asks for a reload: Ctrl+R or Super+R.
#
# @param name [String, nil] The GDK name of the key.
# @param state [Gdk::ModifierType] The modifier keys that are held.
# @return [Boolean] Whether to reload.
def reload_key?(name, state)
  command = state & (Gdk::ModifierType::CONTROL_MASK | Gdk::ModifierType::SUPER_MASK)

  name.to_s.casecmp?("r") && !command.to_i.zero?
end

# Run a block when the reload shortcut is pressed anywhere in the window.
#
# @param window [Gtk::Window] The window to listen in.
# @yield Called to reload.
# @return [void]
def connect_reload_keys(window, &)
  keys = Gtk::EventControllerKey.new
  keys.propagation_phase = :capture

  keys.signal_connect("key-pressed") do |_controller, keyval, _keycode, state|
    pressed = reload_key?(Gdk::Keyval.to_name(keyval), state)

    yield if pressed
    pressed
  end

  window.add_controller(keys)
end

application = Gtk::Application.new("com.tristandunn.calendar", :default_flags)

application.signal_connect("activate") do |app|
  subscriptions = Subscriptions.load

  install_css(subscriptions)

  # Draw immediately from cache, then refresh stale feeds off the main loop.
  EVENTS_BY_DATE.replace(Events.collect(subscriptions, refresh: false))
  window, redraw, button = build_window(app, { subscriptions: subscriptions, settings: Settings.load })
  loader = { subscriptions: subscriptions, redraw: redraw, button: button, running: false }

  button.signal_connect("clicked") { reload_feeds(loader, force: true) }
  connect_reload_keys(window) { reload_feeds(loader, force: true) }
  window.present
  reload_feeds(loader, force: false)
end

application.run([$PROGRAM_NAME] + ARGV)
