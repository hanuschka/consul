require "rails_helper"

# The stream of a livestream phase in the new design (galerie/livestream-newsfeed,
# 09.12.2026): the video with the question beside it, the streams of the phase as rows.
describe "The streams of a livestream phase", type: :request do
  let(:author) { create(:user) }
  let(:projekt) { create(:projekt) }
  let(:phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::LivestreamPhase", active: true,
                                   start_date: 1.day.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:path) { page_path(projekt.page.slug, projekt_phase_id: phase.id) }
  let(:evening) { Time.zone.local(2026, 12, 8, 20, 38) }

  # Nothing is asked of the provider while a stream is saved.
  before do
    allow(YoutubeApi).to receive(:new).and_return(instance_double(YoutubeApi, fetch_video: { "snippet" => {}}))
  end

  # The texts of the livestream in the language of the test run.
  def text(key, **options)
    I18n.t("custom.projekts.projekt_livestreams.#{key}", **options)
  end

  def written(time)
    I18n.l(time, format: text(:date_format))
  end

  def stream(title, starts_at: evening, **attributes)
    ProjektLivestream.create!(projekt_phase: phase, url: "https://www.youtube.com/watch?v=YE7VzlLtp-4",
                              title: title, starts_at: starts_at, **attributes)
  end

  def question(livestream, title)
    ProjektQuestion.create!(projekt_phase: phase, projekt_livestream: livestream, author: author, title: title).tap do |question|
      %w[Spielgeraete Sicherheit].each { |value| ProjektQuestionOption.create!(question: question, value: value) }
    end
  end

  def phase_page
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  def stage
    phase_page.find(".dt-livestream")
  end

  describe "one stream" do
    it "stands alone, with its title and its start written out" do
      stream("Buergerversammlung zum Spielplatz")

      expect(stage[:class].split).not_to include("-list", "-question")
      expect(stage).to have_css(".dt-livestream--main .dt-video iframe.external-video-player", visible: :all)
      expect(stage).to have_css("h3.dt-livestream--title[tabindex='-1']", exact_text: "Buergerversammlung zum Spielplatz")
      expect(stage).to have_css(".dt-livestream--when time[datetime='#{evening.iso8601}']", exact_text: written(evening))
    end

    it "shows no list of streams" do
      stream("Buergerversammlung zum Spielplatz")

      expect(stage).not_to have_css(".dt-livestream--list", visible: :all)
      expect(response.body).not_to include(text(:all_streams))
    end

    it "carries the whole description and the button that opens a long one, which the script shows" do
      record = stream("Buergerversammlung zum Spielplatz", description: "Die Stadt stellt die Entwuerfe vor. " * 40)

      box = stage
      button = box.find("button.js-dt-read-more[hidden]", visible: :all)

      expect(box.find(".dt-livestream--text")[:id]).to eq "dt-livestream-text-#{record.id}"
      expect(box.find(".dt-livestream--text").text).to include("Die Stadt stellt die Entwuerfe vor. " * 39)
      expect(button[:"aria-controls"]).to eq "dt-livestream-text-#{record.id}"
      expect(button[:"aria-expanded"]).to eq "false"
      expect(button[:"data-less-text"]).to eq text(:read_less)
    end

    it "keeps the place for a question that comes in while the stream runs" do
      record = stream("Buergerversammlung zum Spielplatz")

      side = stage.find(".dt-livestream--side", visible: :all)
      live = side.find(".js-livestream-livequestion[aria-live=polite]", visible: :all)

      expect(live[:"data-url"]).to start_with(new_questions_projekt_livestream_path(record.id))
      expect(live).not_to have_css("*", visible: :all)
      expect(side.find(".js-projekt-questions-container", visible: :all)).not_to have_css("*", visible: :all)
    end
  end

  describe "several streams" do
    let(:long_title) { "Auftakt: Was wuenschen sich die Kinder? Ergebnisse der Befragung an der Grundschule Lindenstrasse" }

    it "lists them as rows with the whole title and the start, the shown one marked" do
      shown = stream("Buergerversammlung zum Spielplatz")
      other = stream(long_title, starts_at: evening - 28.days)

      box = stage
      list = box.find("nav.dt-livestream--list")

      expect(box[:class].split).to include("-list")
      expect(list.find("h3.dt-livestream--list-title")[:id]).to eq list[:"aria-labelledby"]
      expect(list).to have_css("h3.dt-livestream--list-title", text: text(:all_streams))
      expect(list).to have_css("h3.dt-livestream--list-title small", exact_text: "2")
      expect(list).to have_css("ul.dt-livestream--rows > li > a.dt-livestream--row[data-remote=true]", count: 2)

      current = list.find("a.dt-livestream--row[aria-current=true]")

      expect(current[:href]).to eq projekt_livestream_path(shown.id)
      expect(current).to have_css(".dt-livestream--row-now", exact_text: text(:now_showing))

      row = list.find("a.dt-livestream--row:not([aria-current])")

      expect(row[:href]).to eq projekt_livestream_path(other.id)
      expect(row).to have_css(".dt-livestream--row-title", exact_text: long_title)
      expect(row).to have_css(".dt-livestream--row-date", exact_text: written(evening - 28.days))
      expect(row).not_to have_css(".dt-livestream--row-now")
    end
  end

  describe "with a question to the stream" do
    it "sets the question beside the video and asks for what comes after it" do
      record = stream("Buergerversammlung zum Spielplatz")
      asked = question(record, "Welches Thema zuerst?")

      box = stage

      expect(box[:class].split).to include("-question")
      expect(box).to have_css(".dt-livestream--side .js-projekt-questions-container.projekt-question-embed .dt-quiz h3",
                              exact_text: "Welches Thema zuerst?")
      expect(box.find(".js-livestream-livequestion", visible: :all)[:"data-url"])
        .to include("current_projekt_question_id=#{asked.id}", "most_recent_question_id=#{asked.id}")
    end
  end

  describe "the video" do
    before { stream("Buergerversammlung zum Spielplatz") }

    it "waits for consent where the instance asks for it" do
      Setting["extended_feature.gdpr.two_click_iframe_solution"] = true

      field = stage.find(".dt-video.js-iframe-consent-wrapper")

      expect(field).to have_css(".dt-video-consent button.js-iframe-consent-button")
      expect(field).to have_css("iframe.external-video-player[data-src*='YE7VzlLtp-4']", visible: :all)
      expect(field).not_to have_css("iframe[src*='YE7VzlLtp-4']", visible: :all)
    end

    it "loads at once without that setting" do
      Setting["extended_feature.gdpr.two_click_iframe_solution"] = nil

      field = stage.find(".dt-video")

      expect(field).to have_css("iframe.external-video-player[src*='YE7VzlLtp-4']", visible: :all)
      expect(field).not_to have_css(".dt-video-consent", visible: :all)
    end
  end

  describe "without a stream" do
    it "says so in the card of an empty list" do
      body = phase_page

      expect(body).to have_css(".projekt-livestream-section .list-empty .list-empty--title", exact_text: text(:empty))
      expect(body).not_to have_css(".dt-livestream")
    end
  end

  describe "another stream is chosen" do
    let!(:shown) { stream("Buergerversammlung zum Spielplatz") }
    let!(:other) { stream("Ortstermin mit dem Planungsbuero", starts_at: evening - 14.days) }

    it "brings it into the page and hands the focus over" do
      get projekt_livestream_path(other.id, format: :js), xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("dt-livestream--main", "Ortstermin mit dem Planungsbuero", "App.DtLivestream.shown();")
      expect(response.body).not_to include("projekt-livestream-container")
    end

    # The old design stays as it was: its component and styles are untouched.
    it "keeps the old markup in the old design" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      get projekt_livestream_path(other.id, format: :js), xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("projekt-livestream-container", "projekt-livestream--navigation")
      expect(response.body).not_to include("dt-livestream", "DtLivestream")
    end
  end

  describe "a question comes in while the stream runs" do
    let!(:shown) { stream("Buergerversammlung zum Spielplatz") }
    let!(:asked) { question(shown, "Thema") }
    let(:hint) { I18n.t("custom.projekts.projekt_questions.new_question_notification", question_title: "Thema") }

    it "says so in a hint with the way to the question" do
      post new_questions_projekt_livestream_path(shown.id, format: :js), xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("dt-notice -info dt-livestream--news js-dt-livestream-news", hint,
                                       projekt_projekt_question_path(projekt, asked.id, format: :js))
      expect(response.body).not_to include("projekt-new-question-notification")
    end

    it "keeps the old hint in the old design" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      post new_questions_projekt_livestream_path(shown.id, format: :js), xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("projekt-new-question-notification", hint)
      expect(response.body).not_to include("dt-livestream--news")
    end
  end
end
