require "rails_helper"

# Rounds of a Mitmachbox survey series on the phase tab Überblick: the row
# "Runde" in the survey card with the series, "Neue Runde starten" (a new phase
# plus a platform round, together or not at all) and "Runde verwerfen".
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

      expect(page).to have_text(t_rounds("title"))
      expect(page.find("[data-mitmachbox-rounds]").text.squish).to eq "Runde 1"
      expect(page).to have_css("button.kern-btn--secondary:not([disabled])", text: t_rounds("start"))
      expect(page).not_to have_css("button[disabled]")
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

      it "offers no disabled button but a way to the questions tab instead" do
        page = card

        expect(page).not_to have_css("button", text: t_rounds("start"))
        expect(page).to have_css("a.kern-btn--secondary[href='#{mitmachbox_questions_adm_projekts_phase_path(projekt_phase)}']",
                                 text: t_rounds("to_questions"))
      end
    end

    context "when the survey is not the last round" do
      let!(:later_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 9) }
      let(:series) { [round(5, 1), round(7, 2), round(9, 3)] }

      before { survey_extras["round_number"] = 2 }

      it "offers no disabled button but a button to the phase of the last round, without an extra line" do
        page = card

        expect(page).not_to have_css("button", text: t_rounds("start"))
        expect(page).not_to have_text t_rounds("later_round", n: 3)
        expect(page).to have_css("a.kern-btn--secondary[href='#{mitmachbox_overview_adm_projekts_phase_path(later_phase)}']",
                                 text: t_rounds("to_round", n: 3))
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
        row = page.find("[data-mitmachbox-rounds]")

        expect(row.all(".kern-label").map(&:text)).to eq ["Runde 1", "Runde 2", "Runde 3"]
        expect(row).to have_css ".kern-badge--primary[aria-current='step']", text: "Runde 3"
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

        expect(form).to have_css("button.kern-btn--small:not(.kern-btn--primary)", text: t_rounds("discard"))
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

  describe "the repair button for a last round without a phase here" do
    let(:series) { [round(5, 1), round(7, 2), round(9, 3, published: false)] }
    let(:repair_path) { mitmachbox_discard_last_round_adm_projekts_phase_path(projekt_phase) }

    before { survey_extras["round_number"] = 2 }

    it "offers Runde 3 verwerfen with its confirm text when no visible phase carries round 3" do
      page = card
      form = page.find("form[action='#{repair_path}']")

      expect(form).to have_css("button", text: "Runde 3 verwerfen")
      expect(form).to have_field("survey_id", type: :hidden, with: "9")
      expect(form["data-turbo-confirm"]).to eq "Runde 3 ist in Consul keiner Phase mehr zugeordnet. Auf der Plattform verwerfen? Danach lässt sich hier wieder eine neue Runde starten."
      expect(form["data-turbo-confirm"]).to eq t_rounds("discard_last_confirm", n: 3)
    end

    it "also counts a hidden phase as not mapped" do
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 9).hide

      expect(card).to have_css("button", text: "Runde 3 verwerfen")
    end

    it "is not offered when a visible phase carries round 3" do
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 9)

      expect(card).not_to have_css("button", text: "Runde 3 verwerfen")
    end

    it "is not offered when round 3 was published" do
      series[2]["published"] = true

      expect(card).not_to have_css("button", text: "Runde 3 verwerfen")
    end

    it "is not offered when this phase is the last round" do
      survey_extras["series"] = [round(5, 1), round(7, 2)]

      expect(card).not_to have_css("button", text: /Runde \d verwerfen/)
    end

    it "has English counterparts for its copy" do
      expect(I18n.t("adm.projekts.phases.mitmachbox_rounds.discard_last", n: 3, locale: :en, raise: true)).to eq "Discard round 3"
      expect(I18n.t("adm.projekts.phases.mitmachbox_rounds.discard_last_confirm", n: 3, locale: :en, raise: true)).to be_present
      expect(I18n.t("adm.projekts.phases.mitmachbox_rounds.errors.round_exists_unnumbered", locale: :en, raise: true)).to be_present
      expect(I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.changed_unnamed", locale: :en, raise: true)).to be_present
    end
  end

  describe "DELETE mitmachbox_discard_last_round" do
    let(:series) { [round(5, 1), round(7, 2), round(9, 3, published: false)] }
    let(:repair_path) { mitmachbox_discard_last_round_adm_projekts_phase_path(projekt_phase) }

    before do
      projekt_phase
      survey_extras["round_number"] = 2
    end

    it "discards the last round on the platform and goes back to this overview with a notice" do
      expect(surveys).to receive(:discard_round).with("9")

      delete repair_path, params: { survey_id: 9 }

      expect(response).to redirect_to(overview_path)
      expect(flash[:notice]).to eq "Runde 3 verworfen."
    end

    it "refuses a survey id that is not in the series of this phase, without a platform call" do
      allow(surveys).to receive(:discard_round)

      delete repair_path, params: { survey_id: 99 }

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to eq t_rounds("errors.round_not_discardable")
      expect(surveys).not_to have_received(:discard_round)
    end

    it "refuses a round of the series that is not the last one, and this phase's own survey" do
      allow(surveys).to receive(:discard_round)

      delete repair_path, params: { survey_id: 5 }
      delete repair_path, params: { survey_id: 7 }
      delete repair_path

      expect(surveys).not_to have_received(:discard_round)
    end

    it "refuses the last round when a visible phase carries it" do
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 9)
      allow(surveys).to receive(:discard_round)

      delete repair_path, params: { survey_id: 9 }

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to be_present
      expect(surveys).not_to have_received(:discard_round)
    end

    it "explains the platform's refusal (answers came in meanwhile)" do
      allow(surveys).to receive(:discard_round)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_not_discardable"))

      delete repair_path, params: { survey_id: 9 }

      expect(response).to redirect_to(overview_path)
      expect(flash[:alert]).to eq t_rounds("errors.round_not_discardable")
    end

    it "is refused for someone who may not update the phase" do
      login_as(create(:user))
      allow(surveys).to receive(:discard_round)

      delete repair_path, params: { survey_id: 9 }

      expect(response).to redirect_to(root_path)
      expect(surveys).not_to have_received(:discard_round)
    end
  end

  describe "removing a round phase the normal way (phase delete and reset)" do
    let!(:round_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 8) }
    let(:round_survey) { { "id" => 8, "round_number" => 2, "previous_round_id" => 7, "series" => [round(7, 1), round(8, 2)] } }
    let(:delete_path) { adm_projekts_phase_path(round_phase) }

    before do
      allow(surveys).to receive(:find).with("8") { round_survey }
      allow(Rails.logger).to receive(:warn)
    end

    it "discards the round on the platform once and hides the phase" do
      expect(surveys).to receive(:discard_round).with("8").once

      delete delete_path

      expect(response).to redirect_to(phases_adm_projekts_projekt_path(projekt))
      expect(ProjektPhase.where(id: round_phase.id)).to be_empty
      expect(ProjektPhase.unscoped.find(round_phase.id).hidden_at).to be_present
    end

    it "does the same for the studio footer's JSON delete" do
      expect(surveys).to receive(:discard_round).with("8").once

      delete delete_path, as: :json

      expect(response).to have_http_status(:ok)
      expect(ProjektPhase.where(id: round_phase.id)).to be_empty
    end

    [
      ["ConflictError", { http_status: 409, api_code: "round_not_discardable" }],
      ["NotFoundError", { http_status: 404 }],
      ["ConnectionError", {}]
    ].each do |error_class, options|
      it "still hides the phase when the platform answers #{error_class}" do
        Mitmachbox::Error # error.rb defines the whole family; Zeitwerk knows it only by this name
        allow(surveys).to receive(:discard_round).and_raise(Mitmachbox.const_get(error_class).new(**options))

        delete delete_path

        expect(response).to redirect_to(phases_adm_projekts_projekt_path(projekt))
        expect(ProjektPhase.where(id: round_phase.id)).to be_empty
        expect(Rails.logger).to have_received(:warn).with(/Mitmachbox/)
      end
    end

    it "still hides the phase when the survey cannot be read" do
      allow(surveys).to receive(:find).with("8").and_raise(Mitmachbox::ConnectionError.new)
      allow(surveys).to receive(:discard_round)

      delete delete_path

      expect(ProjektPhase.where(id: round_phase.id)).to be_empty
      expect(surveys).not_to have_received(:discard_round)
    end

    it "makes no discard call for a survey that is not a round" do
      allow(surveys).to receive(:discard_round)

      delete adm_projekts_phase_path(projekt_phase)

      expect(ProjektPhase.where(id: projekt_phase.id)).to be_empty
      expect(surveys).not_to have_received(:discard_round)
    end

    it "makes no platform call for a Mitmachbox phase without a survey" do
      round_phase.update_columns(mitmachbox_survey_id: nil)
      allow(surveys).to receive(:discard_round)

      delete delete_path

      expect(ProjektPhase.where(id: round_phase.id)).to be_empty
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "makes no platform call for another phase type" do
      other_phase = create(:proposal_phase, projekt: projekt)
      allow(surveys).to receive(:discard_round)

      delete adm_projekts_phase_path(other_phase)

      expect(ProjektPhase.where(id: other_phase.id)).to be_empty
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    describe "reset of the survey" do
      let(:reset_path) { mitmachbox_create_survey_adm_projekts_phase_path(round_phase, reset: 1) }

      before { allow(surveys).to receive(:create).and_return("id" => 70) }

      it "discards the round first and then creates the fresh survey" do
        expect(surveys).to receive(:discard_round).with("8").once.ordered
        expect(surveys).to receive(:create).once.ordered.and_return("id" => 70)

        post reset_path

        expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(round_phase))
        expect(round_phase.reload.mitmachbox_survey_id).to eq "70"
      end

      it "goes on with the reset when the platform refuses" do
        allow(surveys).to receive(:discard_round)
          .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_not_discardable"))

        post reset_path

        expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(round_phase))
        expect(round_phase.reload.mitmachbox_survey_id).to eq "70"
      end

      it "makes no discard call for a survey that is not a round" do
        allow(surveys).to receive(:discard_round)
        allow(surveys).to receive(:find).with("7").and_return(survey)
        projekt_phase.update_columns(mitmachbox_survey_id: 7)

        post mitmachbox_create_survey_adm_projekts_phase_path(projekt_phase, reset: 1)

        expect(surveys).not_to have_received(:discard_round)
        expect(projekt_phase.reload.mitmachbox_survey_id).to eq "70"
      end

      it "makes no platform discard when it is not a reset" do
        allow(surveys).to receive(:discard_round)
        round_phase.update_columns(mitmachbox_survey_id: nil)

        post mitmachbox_create_survey_adm_projekts_phase_path(round_phase)

        expect(surveys).not_to have_received(:discard_round)
      end
    end

    it "lets the source card offer Neue Runde starten again after a fresh round phase was removed" do
      source_survey = survey.merge("series" => [round(7, 1), round(8, 2)])
      allow(surveys).to receive(:find).with("7") { source_survey }
      allow(surveys).to receive(:discard_round) do
        source_survey = survey.merge("series" => [round(7, 1)])
      end

      expect(card).not_to have_css("button", text: t_rounds("start"))

      delete delete_path

      expect(card).to have_css("button:not([disabled])", text: t_rounds("start"))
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

      it "says the series goes on, without a number and without a dangling colon, when the number cannot be found" do
        survey_extras["series"] = nil
        allow(surveys).to receive(:find).with(9).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

        post start_path

        expect(response).to redirect_to(overview_path)
        expect(flash[:alert]).to eq "Die Reihe geht schon weiter. Bitte laden Sie die Seite neu."
        expect(flash[:alert]).to eq t_rounds("errors.round_exists_unnumbered")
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
