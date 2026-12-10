require "rails_helper"

# The voices of an argument phase in the new design (galerie/stimmen-meinungen, 08.12.2026):
# Pro and Contra as two columns of quote cards.
describe "The voices of an argument phase", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ArgumentPhase", active: true,
                                   start_date: 1.day.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:path) { page_path(projekt.page.slug, projekt_phase_id: phase.id) }

  # The texts of the voices in the language of the test run.
  def text(key, **options)
    I18n.t("custom.projekts.projekt_arguments.#{key}", **options)
  end

  def voice(name, pro: true, **attributes)
    phase.projekt_arguments.create!({ name: name, pro: pro, position: "Anwohnerin", note: "Der Platz ist ruhiger." }
                                      .merge(attributes))
  end

  def phase_page
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  def board
    phase_page.find(".dt-voices")
  end

  describe "with voices on both sides" do
    before do
      voice("Miriam Okafor")
      voice("Elif Kaya")
      voice("Bernd Hallwachs", pro: false)
    end

    it "sets them in two columns, each with its word and the number of its voices" do
      expect(board).to have_css(".dt-voices--cols:not(.-single) > section.dt-voices--col", count: 2)
      expect(board).to have_css(".dt-voices--col.-pro h3.dt-voices--head", text: text(:pro))
      expect(board).to have_css(".dt-voices--col.-pro .dt-voices--head small", exact_text: text(:voices, count: 2))
      expect(board).to have_css(".dt-voices--col.-pro i.fa-thumbs-up", visible: :all)
      expect(board).to have_css(".dt-voices--col.-pro article.dt-voice.-pro", count: 2)
      expect(board).to have_css(".dt-voices--col.-con h3.dt-voices--head", text: text(:cons))
      expect(board).to have_css(".dt-voices--col.-con .dt-voices--head small", exact_text: text(:voices, count: 1))
      expect(board).to have_css(".dt-voices--col.-con i.fa-thumbs-down", visible: :all)
      expect(board).to have_css(".dt-voices--col.-con article.dt-voice.-con", count: 1)
    end

    it "carries the switch of the phone, which the script shows" do
      switch = board.find(".dt-voices--switch[role=group][hidden]", visible: :all)

      expect(switch[:"aria-label"]).to eq text(:switch_label)
      expect(switch).to have_css("button[data-side=pro][aria-pressed=false]", text: "#{text(:pro)} · 2", visible: :all)
      expect(switch).to have_css("button[data-side=con][aria-pressed=false]", text: "#{text(:cons)} · 1", visible: :all)
    end
  end

  describe "one voice" do
    it "says first what the person says, then who it is" do
      voice("Miriam Okafor", note: "Der Umsatz ist gestiegen.", position: "Inhaberin Café am Markt")

      card = board.find("article.dt-voice")

      expect(card).to have_css("blockquote .dt-voice--text", exact_text: text(:quote, text: "Der Umsatz ist gestiegen."))
      expect(card).to have_css("blockquote + button + footer .dt-voice--name", exact_text: "Miriam Okafor", visible: :all)
      expect(card).to have_css(".dt-voice--role", exact_text: "Inhaberin Café am Markt")
    end

    it "shows the party behind the position where it is filled in" do
      voice("Ingrid Sommer", position: "Seniorenbeirat", party: "Freie Wähler")

      expect(board).to have_css(".dt-voice--role", exact_text: "Seniorenbeirat · Freie Wähler")
    end

    it "does not double quotation marks somebody typed" do
      voice("Elif Kaya", note: "„Meine Kinder gehen allein zum Bäcker.“")

      expect(board).to have_css(".dt-voice--text", exact_text: text(:quote, text: "Meine Kinder gehen allein zum Bäcker."))
    end

    it "puts the initials in the circle without a picture, titles left out" do
      voice("Dr. Jonas Reuter")

      expect(board.find(".dt-voice--avatar[aria-hidden=true]").text.strip).to eq "JR"
      expect(board).not_to have_css(".dt-voice--avatar img")
    end

    it "puts the picture in the circle" do
      record = voice("Miriam Okafor")
      record.image = Image.new(imageable: record, title: "Miriam Okafor", user: create(:user),
                               attachment: fixture_file_upload("clippy.jpg"))
      record.save!

      expect(board).to have_css(".dt-voice--avatar img[alt='']")
    end

    it "carries the whole text and the button that opens a long one, which the script shows" do
      record = voice("Bernd Hallwachs", pro: false, note: "Ohne Zufahrt geht es nicht. " * 30)

      card = board.find("article.dt-voice.-con")
      button = card.find("button.js-dt-voice-more[hidden]", visible: :all)

      expect(card.find(".dt-voice--text")[:id]).to eq "dt-voice-text-#{record.id}"
      expect(button[:"aria-controls"]).to eq "dt-voice-text-#{record.id}"
      expect(button[:"aria-expanded"]).to eq "false"
      expect(button[:"data-less-text"]).to eq text(:read_less)
      expect(card.find(".dt-voice--text").text).to include("Ohne Zufahrt geht es nicht. " * 29)
    end
  end

  describe "with voices on one side only" do
    it "sets them in two columns without a switch" do
      voice("Miriam Okafor")
      voice("Elif Kaya")

      expect(board).to have_css(".dt-voices--cols.-single > section.dt-voices--col.-pro", count: 1)
      expect(board).not_to have_css(".dt-voices--col.-con", visible: :all)
      expect(board).not_to have_css(".dt-voices--switch", visible: :all)
    end
  end

  describe "without a voice" do
    it "says so in the card of an empty list" do
      body = phase_page

      expect(body).to have_css(".list-empty .list-empty--title", exact_text: text(:empty))
      expect(body).not_to have_css(".dt-voices")
    end
  end
end
