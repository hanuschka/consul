require "rails_helper"

# The notifications of a phase in the new design (galerie/benachrichtigungen, 09.12.2026):
# rows of one card, the newest first and in full, older ones cut after three lines, the five
# newest shown and the rest behind "Ältere Benachrichtigungen zeigen".
describe "The notifications of a phase", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ProjektNotificationPhase", active: true,
                                   start_date: 1.day.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:path) { page_path(projekt.page.slug, projekt_phase_id: phase.id) }

  def notify(title, at:, body: "The first stretch of the street will be closed.")
    phase.projekt_notifications.create!(title: title, body: body, created_at: at, updated_at: at)
  end

  def text(key, **options)
    I18n.t("custom.projekts.projekt_notifications.#{key}", **options)
  end

  def phase_page
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  it "shows the newest first, each with its date written out" do
    first = notify("The participation starts", at: Time.zone.local(2026, 10, 12, 9))
    last = notify("Results published", at: Time.zone.local(2026, 12, 7, 14))
    notify("Site visit in November", at: Time.zone.local(2026, 11, 3, 8))

    log = phase_page.find(".projekt-footer--inner > .dt-messages")
    rows = log.all("ol.dt-messages--list > li.dt-message")

    expect(log.all(".dt-message--title").map(&:text)).to eq(
      ["Results published", "Site visit in November", "The participation starts"]
    )
    expect(rows.first[:id]).to eq("projekt_notification_#{last.id}")
    expect(rows.last[:id]).to eq("projekt_notification_#{first.id}")
    expect(rows.first).to have_css(
      ".dt-message--date time[datetime='2026-12-07']",
      exact_text: I18n.l(Date.new(2026, 12, 7), format: text(:date_format))
    )
    expect(rows.first).to have_css("h3.dt-message--title", exact_text: "Results published")
  end

  it "takes the later one first where two were written in the same moment" do
    at = Time.zone.local(2026, 12, 1, 10)
    notify("Written first", at: at)
    notify("Written second", at: at)

    expect(phase_page.all(".dt-message--title").map(&:text)).to eq(["Written second", "Written first"])
  end

  it "keeps the paragraphs and lines of a text and makes addresses into links" do
    notify("Results published", at: 1.day.ago,
                                body: "The vote is over.\r\n\r\nAll results: https://example.org/results\r\n" \
                                      "Questions to office@example.org <script>alert(1)</script>")

    field = phase_page.find(".dt-message--text.-lines")
    paragraphs = field.all("p")

    expect(paragraphs.size).to eq(2)
    expect(paragraphs.first.text).to eq("The vote is over.")
    expect(paragraphs.last.native.inner_html).to match(/\AAll results: <a.+<\/a>\r?\nQuestions to /)
    expect(field).to have_css("a[href='https://example.org/results'][rel~='nofollow']",
                              exact_text: "https://example.org/results")
    expect(field).to have_css("a[href='mailto:office@example.org']", exact_text: "office@example.org")
    expect(response.body).not_to include("<script>alert(1)</script>")
  end

  it "does not break the lines of a text a second time that brings its own paragraphs" do
    notify("Imported", at: 1.day.ago, body: "<p>First paragraph.</p>\n<p>Second paragraph.</p>")

    body = phase_page

    expect(body).to have_css(".dt-message--text p", count: 2)
    expect(body).not_to have_css(".dt-message--text.-lines")
  end

  it "shows the newest in full and offers to read on in the older ones" do
    older = notify("Site visit in November", at: 3.days.ago)
    newest = notify("Results published", at: 1.day.ago)

    body = phase_page
    newest_row = body.find("#projekt_notification_#{newest.id}")
    older_row = body.find("#projekt_notification_#{older.id}")

    expect(newest_row).not_to have_css("button", visible: :all)
    expect(newest_row).to have_css("#dt-message-text-#{newest.id}.dt-message--text")

    # The button shows once the script has found the text longer than three lines.
    button = older_row.find("button[type=button].js-dt-read-more[hidden]", visible: :all)

    expect(button[:"aria-expanded"]).to eq("false")
    expect(button[:"aria-controls"]).to eq("dt-message-text-#{older.id}")
    expect(button[:"data-more-text"]).to eq(text(:read_more))
    expect(button[:"data-less-text"]).to eq(text(:read_less))
    expect(older_row).to have_css("#dt-message-text-#{older.id}.dt-message--text")
  end

  it "shows up to five without anything to open" do
    5.times { |number| notify("Notification #{number + 1}", at: (10 - number).days.ago) }

    body = phase_page

    expect(body).to have_css(".dt-messages > ol.dt-messages--list > li.dt-message", count: 5)
    expect(body).not_to have_css("details", visible: :all)
  end

  it "shows the five newest of more and keeps the older ones in the page to open" do
    7.times { |number| notify("Notification #{number + 1}", at: (10 - number).days.ago) }

    body = phase_page

    expect(body.all(".dt-messages > ol.dt-messages--list > li .dt-message--title").map(&:text)).to eq(
      ["Notification 7", "Notification 6", "Notification 5", "Notification 4", "Notification 3"]
    )

    block = body.find(".dt-messages > details.dt-messages--older.js-dt-messages-older:not([open])")

    expect(block).to have_css("summary .dt-messages--show", exact_text: text(:show_older, count: 2))
    expect(block).to have_css("summary .dt-messages--hide", exact_text: text(:hide_older), visible: :all)
    expect(block.all("ol.dt-messages--list > li .dt-message--title", visible: :all).map { |title| title.text(:all) }).to eq(
      ["Notification 2", "Notification 1"]
    )
  end

  it "says in the card of an empty list that there is no notification yet" do
    body = phase_page

    expect(body).to have_css(".list-empty .list-empty--title", exact_text: text(:empty))
    expect(body).not_to have_css(".dt-messages")
  end

  describe "in the old design" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "stays as it was" do
      notify("Results published", at: 1.day.ago)

      body = phase_page

      expect(body).to have_content("Results published")
      expect(body).not_to have_css(".dt-messages, .dt-message")
    end
  end
end
