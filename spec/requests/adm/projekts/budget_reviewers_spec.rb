require "rails_helper"

describe "Assigning reviewers in the list of budget proposals", type: :request do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }
  let(:projekt_phase) { budget.projekt_phase }
  let(:anna) { create(:valuator) }
  let(:bert) { create(:valuator) }
  let(:group) { ValuatorGroup.create!(name: "Building office") }
  let!(:first) { create(:budget_investment, heading: budget.heading, title: "Benches by the pond") }
  let!(:second) { create(:budget_investment, heading: budget.heading, title: "Trees in the yard") }
  let!(:third) { create(:budget_investment, heading: budget.heading, title: "Lights in the park") }
  let(:frame) { { "Turbo-Frame" => "budget_list_dialog" } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    budget.valuators << anna << bert
    login_as(create(:administrator).user)
  end

  def assign_to(*investments, **fields)
    post adm_projekts_phase_budget_reviewers_path(projekt_phase),
         params: { investment_ids: investments.map(&:id).join(","), shown_ids: first.id.to_s, **fields },
         headers: frame.merge("Accept" => "text/vnd.turbo-stream.html")
  end

  def save_row(investment, **fields)
    patch adm_projekts_phase_budget_investment_reviewers_path(projekt_phase, investment),
          params: fields, headers: frame.merge("Accept" => "text/vnd.turbo-stream.html")
  end

  # The mails of the given kind as [address, arguments after the valuator].
  def notices(mail)
    enqueued_jobs.map { |job| ActiveJob::Arguments.deserialize(job["arguments"]) }
                 .select { |arguments| arguments[1] == mail }
                 .map { |arguments| arguments.last[:args] }
  end

  describe "for several proposals" do
    it "keeps existing assignments and sends every reviewer one mail with the new proposals" do
      second.valuators << anna
      third.valuators << bert
      clear_enqueued_jobs

      assign_to(first, second, third, valuator_ids: [anna.id])

      expect(first.reload.valuators).to eq [anna]
      expect(second.reload.valuators).to eq [anna]
      expect(third.reload.valuators).to contain_exactly(anna, bert)
      expect(notices("new_valuator_assignments")).to eq [[anna, [first.id, third.id]]]
      expect(notices("new_valuator_assignment")).to be_empty
    end

    it "sends one mail to a reviewer who is chosen by name and through the group" do
      anna.update!(valuator_group: group)
      bert.update!(valuator_group: group)

      assign_to(first, second, valuator_ids: [anna.id], valuator_group_ids: [group.id])

      expect(first.reload.valuator_groups).to eq [group]
      expect(notices("new_valuator_assignments"))
        .to contain_exactly([anna, [first.id, second.id]], [bert, [first.id, second.id]])
      expect(notices("new_valuator_assignment")).to be_empty
    end

    it "does not mail a reviewer again whose group already had the proposal" do
      anna.update!(valuator_group: group)
      first.valuator_groups << group
      clear_enqueued_jobs

      assign_to(first, valuator_ids: [anna.id])

      expect(first.reload.valuators).to eq [anna]
      expect(notices("new_valuator_assignments")).to be_empty
    end

    it "updates the names of the rows on the screen and says how many proposals changed" do
      second.valuators << anna

      assign_to(first, second, valuator_ids: [anna.id])

      expect(response.body).to include("reviewers_budget_investment_#{first.id}")
      expect(response.body).not_to include("reviewers_budget_investment_#{second.id}")
      expect(response.body).to include(I18n.t("adm.projekts.budget_reviewers.create.success", count: 1))
    end

    it "asks for a reviewer when none is chosen" do
      assign_to(first)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include(I18n.t("adm.projekts.budget_reviewers.create.no_reviewers"))
      expect(response.media_type).to eq "text/html"
      expect(response.body).to include(%(value="#{first.id}"))
    end

    it "ignores reviewers who are not released for the budget and proposals of another budget" do
      stranger = create(:valuator)
      foreign = create(:budget_investment)

      assign_to(first, foreign, valuator_ids: [stranger.id, anna.id])

      expect(first.reload.valuators).to eq [anna]
      expect(foreign.reload.valuators).to be_empty
    end

    it "takes everything the search and filters of the list show, without moderated proposals" do
      first.valuators << anna
      third.hide

      get new_adm_projekts_phase_budget_reviewers_path(projekt_phase),
          params: { all: "1", valuator: ["none"] }, headers: frame

      expect(response.body).to include(%(name="investment_ids" value="#{second.id}"))
    end
  end

  describe "for one proposal" do
    it "saves administrator, reviewers and groups and sends the usual mail" do
      administrator = create(:administrator)
      budget.administrators << administrator

      save_row(first, administrator_id: administrator.id, valuator_ids: [anna.id],
                      valuator_group_ids: [group.id])

      expect(first.reload).to have_attributes(administrator: administrator, valuators: [anna],
                                              valuator_groups: [group])
      expect(notices("new_valuator_assignment").size).to eq 1
      expect(notices("new_valuator_assignments")).to be_empty
      expect(response.body).to include("reviewers_budget_investment_#{first.id}",
                                       "administrator_budget_investment_#{first.id}")
    end

    it "removes what is no longer ticked" do
      first.valuators << anna

      save_row(first, valuator_ids: [bert.id])

      expect(first.reload.valuators).to eq [bert]
    end

    it "offers only reviewers of the budget, plus those already assigned" do
      former = create(:valuator)
      stranger = create(:valuator)
      first.valuators << former

      get edit_adm_projekts_phase_budget_investment_reviewers_path(projekt_phase, first), headers: frame

      expect(response.body).to include("valuator_ids_#{anna.id}", "valuator_ids_#{former.id}")
      expect(response.body).not_to include("valuator_ids_#{stranger.id}")

      save_row(first, valuator_ids: [former.id, stranger.id])
      expect(first.reload.valuators).to eq [former]
    end
  end

  describe "the list" do
    def list(params = {})
      get budget_investments_adm_projekts_phase_path(projekt_phase), params: params
      response.parsed_body
    end

    it "offers the boxes and edit links, not for a moderated proposal" do
      third.hide
      page = Nokogiri::HTML(list.to_s)

      expect(page.css("tbody input.adm-table-select").pluck("value"))
        .to contain_exactly(first.id.to_s, second.id.to_s)
      expect(page.css("a.adm-table-people__edit[href*='/reviewers/']").size).to eq 4
      expect(page.css("#budget_investment_#{third.id} a.adm-table-people__edit")).to be_empty
    end

    it "shows the names without boxes and links to staff who may only moderate" do
      first.valuators << anna
      moderator = create(:projekt_manager)
      create(:projekt_manager_assignment, projekt_manager: moderator, projekt: projekt_phase.projekt,
                                          permissions: ["moderate"])
      login_as(moderator.user)

      page = Nokogiri::HTML(list.to_s)

      expect(response).to have_http_status(:ok)
      expect(page.css("#reviewers_budget_investment_#{first.id}").text).to include(anna.description_or_name)
      expect(page.css("input.adm-table-select, a.adm-table-people__edit, dialog.adm-list-dialog"))
        .to be_empty

      assign_to(second, valuator_ids: [anna.id])
      save_row(third, valuator_ids: [anna.id])

      expect(second.reload.valuators).to be_empty
      expect(third.reload.valuators).to be_empty
    end
  end
end
