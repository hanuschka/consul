require "rails_helper"

describe "Projekt events", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { ProjektPhase::EventPhase.create!(projekt: projekt, active: true) }
  let(:start) { 1.week.from_now.change(hour: 18, min: 0) }

  before { set_setting("extended_feature.general.enable_projekt_events_page", "active") }

  def html
    Capybara.string(response.body)
  end

  def key(name, **options)
    I18n.t("custom.projekt_events.#{name}", **options)
  end

  def event(**attributes)
    create(:projekt_event, **{ projekt_phase: phase, datetime: start }.merge(attributes))
  end

  describe "the list" do
    it "opens on what is coming" do
      event(title: "Walk through the park")
      event(title: "Autumn fair", datetime: 2.weeks.ago)

      get projekt_events_path

      expect(response.body).to include "Walk through the park"
      expect(response.body).not_to include "Autumn fair"
    end

    it "opens on all events when nothing is coming" do
      event(title: "Autumn fair", datetime: 2.weeks.ago)

      get projekt_events_path

      expect(response.body).to include "Autumn fair"
    end

    it "shows that nothing is coming to who chooses the coming events" do
      event(title: "Autumn fair", datetime: 2.weeks.ago)

      get projekt_events_path(filter: "incoming")

      expect(response.body).not_to include "Autumn fair"
    end

    it "counts an event that still runs as coming" do
      event(title: "Open week", datetime: 1.day.ago, end_datetime: 2.days.from_now)
      event(title: "Autumn fair", datetime: 2.weeks.ago)

      get projekt_events_path

      expect(response.body).to include "Open week"
      expect(response.body).not_to include "Autumn fair"
    end

    it "finds events by every word in title, description or place" do
      event(title: "Walk through the park", location: "Main entrance")
      event(title: "Planning workshop", description: "<p>About the new park</p>")
      event(title: "Autumn fair")

      get projekt_events_path(search: "park entrance")

      expect(response.body).to include "Walk through the park"
      expect(response.body).not_to include "Planning workshop"
      expect(response.body).not_to include "Autumn fair"
      expect(html).to have_css("input[name='search'][value='park entrance']" \
                               "[placeholder='#{I18n.t("custom.list_toolbar.search_placeholder.events")}']")
    end

    it "searches the calendar as well" do
      event(title: "Walk through the park")
      event(title: "Autumn fair")

      get projekt_events_path(month: start.strftime("%Y-%m"), search: "fair")

      expect(html).to have_css(".dt-calendar--daylist li.dt-event-short", text: "Autumn fair", visible: :all)
      expect(html).not_to have_css(".dt-calendar--daylist li.dt-event-short", text: "Walk through the park",
                                                                              visible: :all)
    end

    it "leads from the title of an event to its page" do
      listed = event(title: "Walk through the park")

      get projekt_events_path

      expect(html).to have_link "Walk through the park", href: projekt_event_path(listed)
    end

    it "says where the event stands instead of showing the form" do
      event(registration_enabled: true, max_attendees: 12)

      get projekt_events_path

      expect(html).to have_css(".dt-event-status[data-kind='spots']", text: key("status.spots", count: 12))
      expect(html).not_to have_css("form[action*='projekt_event_registrations']")
    end
  end

  # Slim since the page of the event holds the rest: picture on the left with the sheet of
  # the day on it, when and where, two lines of the description and the chips (Tobias,
  # 06.12.2026, runde2-karte.html: B, A, A).
  describe "the card of an event in the list" do
    it "shows the sheet of the day, when and where and the description as plain text" do
      event(title: "Walk through the park", location: "Main entrance",
            description: "<p>We walk <b>together</b>.</p><p>Bring&nbsp;shoes.</p>")

      get projekt_events_path

      card = html.find("ul.dt-event-cards li.dt-event-card.-no-image")
      expect(card).to have_css(".dt-event-card--side .dt-date-sheet", text: start.day.to_s)
      expect(card).to have_css(".dt-event-card--when", text: "Main entrance")
      expect(card).to have_css(".dt-event-card--teaser", exact_text: "We walk together. Bring shoes.")
      expect(card).not_to have_css(".dt-event-card--teaser b")
    end

    it "leaves weblink, language and the single offers for accessibility to the page" do
      event(weblink: "www.example.org/park", language: "Deutsch",
            wheelchair_accessible: true, induction_loop_available: true)

      get projekt_events_path

      card = html.find("li.dt-event-card")
      expect(card).not_to have_text "example.org"
      expect(card).not_to have_text "Deutsch"
      expect(card).not_to have_text ProjektEvent.human_attribute_name(:induction_loop_available)
      expect(card).to have_css(".dt-event-card--chips .dt-event-status.-access",
                               text: key("card.accessibility"))
    end

    it "has no chip for accessibility where the event names none" do
      event

      get projekt_events_path

      expect(html).not_to have_css(".dt-event-status.-access")
    end

    it "shows the pattern of events without any symbol where neither event nor project has a picture" do
      event

      get projekt_events_path

      expect(html).to have_css("li.dt-event-card.-no-image .dt-event-card--side .dt-date-sheet")
      expect(html).not_to have_css(".dt-event-card--side > i")
      expect(html).not_to have_css(".dt-event-card--image")
    end

    it "shows the picture of the project with its credit where the event has none, as its page does" do
      image = projekt.page.build_image(user: create(:user), credits: "City archive", title: "Picture")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)
      event

      get projekt_events_path

      card = html.find("li.dt-event-card.-image")
      expect(card).to have_css(".dt-event-card--side img.dt-event-card--image[alt='']")
      expect(card).to have_css(".dt-event-card--side .image-credit-label", text: "City archive")
      expect(card).not_to have_css(".dt-event-card--side > i")
    end

    it "marks what is over" do
      event(title: "Autumn fair", datetime: 2.weeks.ago)

      get projekt_events_path(filter: "past")

      expect(html).to have_css("li.dt-event-card.-past .dt-event-status[data-kind='past']")
    end

    it "stands below a heading of its month, its title one level lower" do
      first = start.next_month.beginning_of_month.change(hour: 18)
      event(title: "Walk through the park", datetime: first)
      event(title: "Planting trees", datetime: first + 1.day)
      event(title: "Results evening", datetime: first.next_month)

      get projekt_events_path

      months = html.all("section.dt-event-month")
      expect(months.map { |month| month.find("h2").text })
        .to eq [I18n.l(first.to_date, format: "%B %Y"), I18n.l(first.next_month.to_date, format: "%B %Y")]
      expect(months.first).to have_css("li.dt-event-card h3", count: 2)
      expect(months.last).to have_css("li.dt-event-card h3", text: "Results evening")
    end

    it "names the weekday of its day" do
      event

      get projekt_events_path

      expect(html).to have_css(".dt-event-card--when time[datetime='#{start.iso8601}']",
                               text: I18n.l(start.to_date, format: "%a"))
    end
  end

  describe "the calendar" do
    it "shows the month of an address with a month instead of the list" do
      event(title: "Walk through the park")

      get projekt_events_path(month: start.strftime("%Y-%m"))

      expect(html).to have_css("table.dt-calendar--grid")
      expect(html).to have_css(".dt-calendar--daylist:not([hidden]) li.dt-event-short",
                               text: "Walk through the park")
      expect(html).not_to have_css(".dt-event-card")
    end

    it "is shown where the visitor chose it in the switch of the views" do
      event(title: "Walk through the park")

      get projekt_events_path, headers: { "Cookie" => "events_view=calendar" }

      expect(html).to have_css("h2#dt-calendar-title", text: I18n.l(start.to_date, format: "%B %Y"))
      expect(html).to have_css(".js-resource-list-view-option[data-view-mode='calendar'][aria-pressed='true']")
      expect(html).not_to have_css(".list-toolbar--count")
      expect(html).not_to have_css(".list-head a[href*='filter=']")
    end

    it "gives way to the tiles the visitor chose, also at an address with a month" do
      event(title: "Walk through the park")

      get projekt_events_path(month: start.strftime("%Y-%m")), headers: { "Cookie" => "events_view=tiles" }

      expect(html).not_to have_css("table.dt-calendar--grid")
      expect(html).to have_css(".dt-event-card", text: "Walk through the park")
      expect(html).to have_css(".js-resource-list-view-option[data-view-mode='tiles'][aria-pressed='true']")
    end

    it "links its days and months to the page it stands on" do
      event

      get projekt_events_path(month: start.strftime("%Y-%m"))

      expect(html).to have_css("a[data-dt-calendar-day][href^='#{projekt_events_path}?']")
      expect(html).to have_css(".dt-calendar--head a[href^='#{projekt_events_path}?month=']", minimum: 2)
    end
  end

  describe "the page of an event" do
    it "shows title, day, time and place" do
      shown = event(title: "Walk through the park", location: "Town hall",
                    end_datetime: start + 2.hours)

      get projekt_event_path(shown)

      expect(response).to have_http_status(:ok)
      expect(html).to have_css("main.dt-detail-event h1.dt-detail-title", text: "Walk through the park")
      expect(html).to have_css(".dt-detail-head .dt-date-sheet[aria-hidden='true']", text: start.day.to_s)
      expect(html).to have_css(".dt-detail-meta", text: "18:00–20:00")
      expect(html).to have_css(".dt-detail-meta", text: "Town hall")
      expect(html).to have_css(".sidebar .dt-detail-facts", text: "Town hall")
    end

    it "is found while the list of events is switched off" do
      set_setting("extended_feature.general.enable_projekt_events_page", nil)

      get projekt_event_path(event)

      expect(response).to have_http_status(:ok)
    end

    it "is not found for an event of a phase that is switched off" do
      phase.update!(active: false)

      expect { get projekt_event_path(event) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "names what the event offers for accessibility and its language" do
      shown = event(wheelchair_accessible: true, language: "German")

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-detail-section", text: key("show.access.title_both"))
      expect(html).to have_css(".dt-event-access li", text: ProjektEvent.human_attribute_name(:wheelchair_accessible))
      expect(html).to have_css(".dt-event-access li", text: "German")
    end

    it "has no registration where the event asks for none" do
      get projekt_event_path(event)

      expect(html).not_to have_css(".dt-event-registration")
      expect(html).not_to have_css(".projekt-event-register-link")
    end

    it "offers the registration with named fields below the event" do
      shown = event(registration_enabled: true, max_attendees: 12)
      block = "#projekt-event-registration-#{shown.id}"

      get projekt_event_path(shown)

      expect(html).to have_css("section#{block} h2", text: key("registration.title"))
      expect(html).to have_css("#{block} .dt-detail-form--subline",
                               text: key("registration.spots_available", available: 12, total: 12))
      expect(html).to have_css("#{block} form[data-remote='true']" \
                               "[action='#{projekt_event_projekt_event_registrations_path(shown)}']")
      %w[first_name last_name email].each do |field|
        field_id = "projekt-event-registration-#{shown.id}_projekt_event_registration_#{field}"
        expect(html).to have_css("#{block} label[for='#{field_id}']", text: key("registration.#{field}"))
        expect(html).to have_css("#{block} input##{field_id}")
      end
      expect(html).to have_css(".sidebar a.projekt-event-register-link[href='#{block}']")
    end

    it "offers the waitlist once the event is fully booked" do
      shown = event(registration_enabled: true, max_attendees: 1)
      shown.projekt_event_registrations.create!(first_name: "Bo", last_name: "Beispiel",
                                                email: "bo@example.org", &:skip_email_confirmation!)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-status[data-kind='full']", text: key("status.full"))
      expect(html).to have_button key("registration.join_waitlist")
    end

    it "shows the visitor the own registration with the way to cancel it" do
      user = create(:user)
      shown = event(registration_enabled: true, max_attendees: 12)
      registration = shown.projekt_event_registrations.create!(
        first_name: "Anna", last_name: "Beispiel", email: user.email, user: user, &:skip_email_confirmation!
      )
      login_as(user)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-status[data-kind='own_confirmed']", text: key("status.own_confirmed"))
      expect(html).to have_css(".dt-event-registration--own li", text: "Anna Beispiel")
      expect(html).to have_css(
        "form[action='#{projekt_event_projekt_event_registration_path(shown, registration)}'] " \
        "input[type='submit'][aria-label='#{key("registration.cancel_for", name: "Anna Beispiel")}']"
      )
      expect(html).to have_css("details.dt-event-registration--more form", visible: :all)
    end

    it "closes the registration once the event has begun" do
      shown = event(registration_enabled: true, datetime: 1.hour.ago, end_datetime: 1.hour.from_now)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-registration", text: key("registration.closed"))
      expect(html).not_to have_css(".dt-event-registration form")
      expect(html).not_to have_css(".projekt-event-register-link")
    end

    it "marks an event that is over and shows no registration" do
      shown = event(registration_enabled: true, datetime: 2.weeks.ago)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-status[data-kind='past']", text: key("status.past"))
      expect(html).not_to have_css(".dt-event-registration")
    end

    it "names the weekday and marks the day as a date for machines" do
      shown = event(end_datetime: start + 2.hours)

      get projekt_event_path(shown)

      weekday = I18n.l(start.to_date, format: "%a")
      expect(html).to have_css(".sidebar .dt-detail-facts time[datetime='#{start.iso8601}']", text: weekday)
      expect(html).to have_css(".dt-detail-meta time[datetime='#{start.iso8601}']", text: weekday)
    end

    it "says when and where once in the card beside the text, without the places" do
      shown = event(registration_enabled: true, max_attendees: 12, weblink: "https://example.org/walk")

      get projekt_event_path(shown)

      expect(html).not_to have_css(".sidebar .dt-detail-facts", text: key("show.facts.spots"))
      expect(html).to have_css(".sidebar .dt-detail-facts a.dt-event-weblink[href='https://example.org/walk']")
      # On a phone the lines below the title take the place of the card, the weblink included.
      expect(html).to have_css(".dt-detail-meta a.dt-event-weblink[href='https://example.org/walk']")
      expect(html).to have_css(".sidebar h2.dt-sr", text: key("show.support_title"))
    end

    it "offers the event as a calendar file" do
      shown = event(title: "Walk; through, the park", location: "Town hall",
                    end_datetime: start + 2.hours, description: "<p>Bring shoes.</p>")

      get projekt_event_path(shown)
      expect(html).to have_link(key("ical.link"), href: projekt_event_path(shown, format: :ics))

      get projekt_event_path(shown, format: :ics)

      expect(response.media_type).to eq "text/calendar"
      expect(response.headers["Content-Disposition"]).to include "attachment"
      body = response.body
      expect(body).to start_with "BEGIN:VCALENDAR\r\n"
      expect(body).to include "SUMMARY:Walk\\; through\\, the park\r\n"
      expect(body).to include "DTSTART:#{start.utc.strftime("%Y%m%dT%H%M%SZ")}\r\n"
      expect(body).to include "DTEND:#{(start + 2.hours).utc.strftime("%Y%m%dT%H%M%SZ")}\r\n"
      expect(body).to include "LOCATION:Town hall\r\n"
      expect(body).to include "Bring shoes."
      expect(body).to include "URL:#{projekt_event_url(shown)}"
      expect(body.split("\r\n").map(&:bytesize).max).to be <= 75
    end

    it "says at the form what happens with the details and sends them bindingly" do
      shown = event(registration_enabled: true)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-registration--privacy a[href='/privacy']",
                               text: key("registration.privacy_link"))
      expect(html).to have_button key("registration.submit")
    end

    it "gives who is registered the calendar file at the registration" do
      user = create(:user)
      shown = event(registration_enabled: true)
      shown.projekt_event_registrations.create!(first_name: "Anna", last_name: "Beispiel", email: user.email,
                                                user: user, &:skip_email_confirmation!)
      login_as(user)

      get projekt_event_path(shown)

      expect(html).to have_css(".dt-event-registration--ical a[href='#{projekt_event_path(shown, format: :ics)}']")
    end

    it "shows up to three coming events of the same project below" do
      shown = event(title: "Walk through the park")
      coming = (1..4).map { |n| event(title: "Coming #{n}", datetime: start + n.days) }
      event(title: "Long over", datetime: 2.weeks.ago)
      create(:projekt_event, title: "Other project", datetime: start + 1.day)

      get projekt_event_path(shown)

      more = html.find("section.dt-event-more")
      expect(more).to have_css("h2", text: key("more.title"))
      expect(more).to have_css(".dt-event-short", count: 3)
      expect(more.text).to include(*coming.first(3).map(&:title))
      expect(more.text).not_to include("Coming 4", "Walk through the park", "Long over", "Other project")
    end

    it "has no list of more events where the project has none coming" do
      get projekt_event_path(event)

      expect(html).not_to have_css(".dt-event-more")
    end

    it "describes the event for search engines and shares its picture" do
      image = projekt.page.build_image(user: create(:user), title: "Picture")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)
      shown = event(title: "Walk through the park", location: "Town hall")

      get projekt_event_path(shown)

      data = JSON.parse(html.find("script[type='application/ld+json']", visible: :all).text(:all))
      expect(data).to include("@type" => "Event", "name" => "Walk through the park",
                              "startDate" => start.iso8601, "url" => projekt_event_url(shown))
      expect(data["location"]).to include("name" => "Town hall")
      expect(data["image"]).to include "/rails/active_storage/"
      expect(html.find("meta#ogimage", visible: :all)[:content]).to include "/rails/active_storage/"
      expect(html.find("meta#ogdescription", visible: :all)[:content]).to include "Town hall"
    end

    it "leads the administration to the event in /adm, and nobody else" do
      shown = event
      adm_path = adm_projekts_phase_projekt_event_path(phase, shown)

      get projekt_event_path(shown)
      expect(html).not_to have_link(href: adm_path)

      login_as(create(:administrator).user)
      get projekt_event_path(shown)
      expect(html).to have_link(href: adm_path)
    end
  end
end
