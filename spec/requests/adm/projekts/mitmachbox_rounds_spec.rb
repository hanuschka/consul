require "rails_helper"

# Rounds of a Mitmachbox survey series on the phase tab Überblick: the card
# "Runden" with the series row, "Neue Runde starten" (a new phase plus a
# platform round, together or not at all) and "Runde verwerfen".
describe "Adm Mitmachbox rounds", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) { create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Mitmachbox", mitmachbox_survey_id: 7) }
  let(:current_version) { { "id" => 29, "version_number" => 1 } }
  let(:series) { nil }
  let(:survey_extras) { {} }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "open", "responses_count" => 0,
      "round_number" => nil, "previous_round_id" => nil, "series" => series,
      "draft_version" => nil, "current_version" => current_version,
      "current_version_id" => current_version&.fetch("id") }.merge(survey_extras)
  end
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: instance_double(Mitmachbox::Resources::Versions)) }
  let(:overview_path) { mitmachbox_overview_adm_projekts_phase_path(projekt_phase) }

  before do
    # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
    Mitmachbox::Error
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(surveys).to receive(:find).with("7") { survey }
    login_as(admin)
  end

  def t_rounds(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_rounds.#{key}", locale: :de, **options)
  end

  def card
    get overview_path
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  def round(id, number, published: true)
    { "id" => id, "round_number" => number, "state" => "open", "published" => published }
  end

  describe "the card on the overview" do
    it "offers Neue Runde starten for a published survey that is the last of its series" do
      page = card

      expect(page).to have_text t_rounds("title")
      expect(page).to have_text t_rounds("intro")
      expect(page).to have_css("button:not([disabled])", text: t_rounds("start"))
      expect(page).not_to have_text t_rounds("requires_published")
      expect(page).not_to have_text t_rounds("series")
    end

    it "asks to confirm the number of the round that would be created" do
      survey_extras["round_number"] = 2
      survey_extras["series"] = [round(5, 1), round(7, 2)]

      page = card
      form = page.find("form[action='#{mitmachbox_start_round_adm_projekts_phase_path(projekt_phase)}']")

      expect(form["data-turbo-confirm"]).to eq t_rounds("start_confirm", n: 3)
    end

    context "without a published version" do
      let(:current_version) { nil }

      it "disables the button and says why" do
        page = card

        expect(page).to have_css("button[disabled]", text: t_rounds("start"))
        expect(page).to have_text t_rounds("requires_published")
      end
    end

    context "when the survey is not the last round" do
      let!(:later_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 9) }
      let(:series) { [round(5, 1), round(7, 2), round(9, 3)] }

      before { survey_extras["round_number"] = 2 }

      it "disables the button, names the last round and links to its phase" do
        page = card

        expect(page).to have_css("button[disabled]", text: t_rounds("start"))
        expect(page).to have_text t_rounds("later_round", n: 3)
        expect(page).to have_link t_rounds("to_round", n: 3), href: mitmachbox_overview_adm_projekts_phase_path(later_phase)
      end
    end

    context "when the last round has no phase in this projekt" do
      let(:series) { [round(5, 1), round(7, 2), round(9, 3)] }

      before { survey_extras["round_number"] = 2 }

      it "names the last round without a link" do
        page = card

        expect(page).to have_text t_rounds("later_round", n: 3)
        expect(page).not_to have_link t_rounds("to_round", n: 3)
      end
    end

    context "with a series" do
      let(:series) { [round(5, 1), round(6, 2), round(7, 3)] }
      let!(:second_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 6) }

      before do
        survey_extras["round_number"] = 3
        # A hidden phase and a phase of another projekt do not count as the phase of round 1.
        create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 5).hide
        create(:mitmachbox_phase, mitmachbox_survey_id: 5)
      end

      it "shows the series row: mapped rounds link to their phase, the current one and unmapped ones do not" do
        page = card
        row = page.find("p", text: /#{t_rounds("series")}:/)

        expect(row.text.squish).to eq "#{t_rounds("series")}: Runde 1 · Runde 2 · Runde 3"
        expect(row).to have_link "Runde 2", href: mitmachbox_overview_adm_projekts_phase_path(second_phase)
        expect(row).not_to have_link "Runde 1"
        expect(row).not_to have_link "Runde 3"
        expect(row).to have_css "strong", text: "Runde 3"
      end
    end

    describe "Runde verwerfen" do
      let(:current_version) { nil }
      let(:series) { [round(5, 1), round(7, 2, published: false)] }

      before do
        survey_extras["round_number"] = 2
        survey_extras["previous_round_id"] = 5
      end

      it "is offered for a later round that was never published, has no answers and is the last of its series" do
        page = card
        form = page.find("form[action='#{mitmachbox_discard_round_adm_projekts_phase_path(projekt_phase)}']")

        expect(form).to have_css("button", text: t_rounds("discard"))
        expect(form["data-turbo-confirm"]).to eq t_rounds("discard_confirm", n: 2)
      end

      it "is not offered for round 1" do
        survey_extras["previous_round_id"] = nil

        expect(card).not_to have_css("button", text: t_rounds("discard"))
      end

      it "is not offered once the round has a published version" do
        survey_extras["current_version"] = { "id" => 29, "version_number" => 1 }
        survey_extras["current_version_id"] = 29

        expect(card).not_to have_css("button", text: t_rounds("discard"))
      end

      it "is not offered once the round has answers" do
        survey_extras["responses_count"] = 3

        expect(card).not_to have_css("button", text: t_rounds("discard"))
      end

      it "is not offered when a later round exists" do
        survey_extras["series"] = [round(5, 1), round(7, 2, published: false), round(9, 3)]

        expect(card).not_to have_css("button", text: t_rounds("discard"))
      end
    end
  end

  describe "POST mitmachbox_start_round" do
    let(:start_path) { mitmachbox_start_round_adm_projekts_phase_path(projekt_phase) }

    before { projekt_phase }

    it "creates the new phase and the platform round together and goes to the new phase" do
      expect(surveys).to receive(:start_round).and_return("id" => 61, "round_number" => 2)

      expect { post start_path }.to change { ProjektPhase.count }.by(1)

      new_phase = ProjektPhase::MitmachboxPhase.find_by!(mitmachbox_survey_id: "61")
      expect(new_phase.projekt).to eq projekt
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(new_phase))
      expect(flash[:notice]).to eq t_rounds("started", n: 2)
      expect(flash[:notice]).to eq "Runde 2 angelegt. Laufzeit und Boxen stellen Sie in dieser Phase ein."
    end

    it "names the round after the series when the source is a later round" do
      survey_extras["round_number"] = 2
      expect(surveys).to receive(:start_round).and_return("id" => 61, "round_number" => 3)

      post start_path

      expect(flash[:notice]).to eq t_rounds("started", n: 3)
    end

    describe "when the series already has a later round (double click, second admin)" do
      let(:error) do
        Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_exists", details: { "latest_round_id" => 9 })
      end

      before do
        survey_extras["round_number"] = 2
        survey_extras["series"] = [round(5, 1), round(7, 2), round(9, 3)]
        allow(surveys).to receive(:start_round).and_raise(error)
      end

      it "creates no second phase and says how far the series goes" do
        expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

        expect(response).to redirect_to(overview_path)
        expect(flash[:alert]).to eq "Die Reihe geht schon bis Runde 3. Die neue Runde startet aus der letzten Runde."
      end

      it "reads the number from the latest round itself when the series does not name it" do
        survey_extras["series"] = nil
        allow(surveys).to receive(:find).with(9).and_return("id" => 9, "round_number" => 4)

        post start_path

        expect(flash[:alert]).to eq t_rounds("errors.round_exists", n: 4)
      end

      it "falls back to the general conflict text when the number cannot be found" do
        survey_extras["series"] = nil
        allow(surveys).to receive(:find).with(9).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

        post start_path

        expect(response).to redirect_to(overview_path)
        expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.conflict", locale: :de, message: nil)
      end
    end

    it "says the survey has no published version for a plain 409 and creates no phase" do
      allow(surveys).to receive(:start_round)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "conflict", api_message: "No published version to continue"))

      expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to eq "Die Umfrage hat noch keine veröffentlichte Version."
    end

    it "explains a survey that was not created from Consul" do
      allow(surveys).to receive(:start_round)
        .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "consul_survey"))

      expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

      expect(flash[:alert]).to eq t_rounds("errors.consul_survey")
    end

    it "names an unreachable platform and leaves the source phase as it was" do
      allow(surveys).to receive(:start_round).and_raise(Mitmachbox::ConnectionError.new)

      expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
      expect(projekt_phase.reload.mitmachbox_survey_id).to eq "7"
    end

    it "uses the general sentence for any other refusal" do
      allow(surveys).to receive(:start_round)
        .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "invalid", api_message: "Title can't be blank"))

      expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

      expect(flash[:alert]).to eq t_rounds("errors.failed")
    end

    it "does nothing before the survey exists on the platform" do
      projekt_phase.update_columns(mitmachbox_survey_id: nil)

      expect { post start_path }.not_to change { ProjektPhase.unscoped.count }

      expect(response).to redirect_to(overview_path)
      expect(surveys).not_to have_received(:find)
    end
  end

  describe "DELETE mitmachbox_discard_round" do
    let(:discard_path) { mitmachbox_discard_round_adm_projekts_phase_path(projekt_phase) }
    let!(:previous_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 5) }
    let(:current_version) { nil }
    let(:series) { [round(5, 1), round(7, 2, published: false)] }

    before do
      survey_extras["round_number"] = 2
      survey_extras["previous_round_id"] = 5
    end

    it "discards the round, hides its phase and goes to the previous round's phase" do
      expect(surveys).to receive(:discard_round).with("7")

      delete discard_path

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(previous_phase))
      expect(flash[:notice]).to eq "Runde 2 verworfen."
      expect(ProjektPhase.where(id: projekt_phase.id)).to be_empty
    end

    it "goes to the phase list when the previous round has no phase here" do
      previous_phase.hide
      allow(surveys).to receive(:discard_round)

      delete discard_path

      expect(response).to redirect_to(phases_adm_projekts_projekt_path(projekt))
      expect(flash[:notice]).to eq t_rounds("discarded", n: 2)
    end

    it "keeps the phase and explains when the round got answers meanwhile" do
      allow(surveys).to receive(:discard_round)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_not_discardable"))

      delete discard_path

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to eq t_rounds("errors.round_not_discardable")
      expect(projekt_phase.reload.mitmachbox_survey_id).to eq "7"
      expect(projekt_phase.hidden_at).to be_nil
    end
  end

  describe "without the right to update the phase" do
    before { login_as(create(:user)) }

    it "refuses the card and both actions the way the other phase actions do" do
      allow(surveys).to receive(:start_round)
      allow(surveys).to receive(:discard_round)

      get overview_path
      expect(response).to redirect_to(root_path)

      expect { post mitmachbox_start_round_adm_projekts_phase_path(projekt_phase) }
        .not_to change { ProjektPhase.unscoped.count }
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized")

      delete mitmachbox_discard_round_adm_projekts_phase_path(projekt_phase)
      expect(response).to redirect_to(root_path)

      expect(surveys).not_to have_received(:start_round)
      expect(surveys).not_to have_received(:discard_round)
    end
  end

  describe "for a phase that is not a Mitmachbox phase" do
    let(:other_phase) { create(:proposal_phase, projekt: projekt) }

    it "redirects to the phase list instead of failing" do
      post mitmachbox_start_round_adm_projekts_phase_path(other_phase)
      expect(response).to redirect_to(phases_adm_projekts_projekt_path(projekt))

      delete mitmachbox_discard_round_adm_projekts_phase_path(other_phase)
      expect(response).to redirect_to(phases_adm_projekts_projekt_path(projekt))
    end
  end
end
