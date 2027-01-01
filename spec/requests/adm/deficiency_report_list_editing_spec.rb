require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Changing values in the list of deficiency reports", type: :request do
  include ActiveJob::TestHelper

  let(:frame) { { "Turbo-Frame" => "adm_list_dialog" } }
  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }
  let(:officer) { create(:deficiency_report_officer) }
  let(:colleague) { create(:deficiency_report_officer) }
  let(:open_status) { create(:deficiency_report_status, title: "Open") }
  let(:done_status) { create(:deficiency_report_status, title: "Done", archive_reports: true) }
  let(:watcher) { create(:user) }
  let(:report) { create(:deficiency_report, status: open_status) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(manager)
  end

  def watch(user)
    create(:deficiency_report_watch, deficiency_report: report, user: user)
  end

  def open_form(part)
    get edit_adm_deficiency_reports_deficiency_report_values_path(report, part: part), headers: frame
  end

  def save(part, **values)
    patch adm_deficiency_reports_deficiency_report_values_path(report, part: part),
          params: { deficiency_report: values },
          headers: frame.merge("Accept" => "text/vnd.turbo-stream.html")
  end

  def save_on_page(**values)
    patch update_administer_adm_deficiency_reports_deficiency_report_path(report),
          params: { deficiency_report: values }
  end

  def pencils
    get adm_deficiency_reports_deficiency_reports_list_path

    Nokogiri::HTML(response.body).css("#deficiency_report_#{report.id} a.adm-table-people__edit")
            .map { |link| link["href"][/part=(\w+)/, 1] }
  end

  def page
    Capybara.string(response.body)
  end

  def choice(label)
    page.find(".adm-choice", text: label)
  end

  def hint_of(label)
    choice(label).find("input[type=radio]")["data-hint"]
  end

  def text_of(key, **)
    I18n.t("adm.deficiency_reports.deficiency_report_values.#{key}", **)
  end

  def mails_of
    clear_enqueued_jobs
    yield

    enqueued_jobs.select { |job| job["job_class"].include?("Mail") }
                 .map { |job| [job["arguments"].first(2), job["arguments"].last["args"]] }
                 .sort_by(&:to_s)
  end

  describe "the pencils" do
    before { [report, create(:deficiency_report_intake_channel)] }

    it "stand next to the values the report page offers" do
      officer
      Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"] = "active"
      expect(pencils).to match_array %w[status category responsible intake_channel]

      Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"] = ""
      expect(pencils).to match_array %w[status category responsible]
      save("intake_channel", deficiency_report_intake_channel_id: "")
      expect(response).to have_http_status(:not_found)
    end

    it "are missing for a hidden report" do
      report.hide

      get adm_deficiency_reports_deficiency_reports_list_path(hidden_state: ["hidden"])

      expect(page).to have_css "#deficiency_report_#{report.id}"
      expect(page).to have_no_css "a.adm-table-people__edit"
    end

    it "lead to the report page outside of the dialog" do
      get edit_adm_deficiency_reports_deficiency_report_values_path(report, part: "status")

      expect(response).to redirect_to adm_deficiency_reports_deficiency_report_path(report)
    end
  end

  describe "the status" do
    before { report.update_column(:status_changed_at, 1.month.ago) }

    it "is saved with its date and in the change history, and the row is drawn again" do
      expect { save("status", deficiency_report_status_id: done_status.id) }
        .to change { report.reload.own_and_associated_audits.count }.by(1)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("target=\"deficiency_report_#{report.id}\"", "Done",
                                       "id=\"edit_status_deficiency_report_#{report.id}\"")
      expect(report.reload.status).to eq done_status
      expect(report.status_changed_at).to be_within(1.minute).of(Time.current)
    end

    it "sends the same emails as the report page" do
      Setting["deficiency_reports.send_feedback_form_link"] = "active"
      watch(watcher)
      watch(manager)

      from_list = mails_of { save("status", deficiency_report_status_id: done_status.id) }
      report.reload.update!(status: open_status)
      from_page = mails_of { save_on_page(deficiency_report_status_id: done_status.id) }

      expect(from_list.size).to eq 3
      expect(from_list).to eq from_page
    end

    it "sends nothing when it stays the same" do
      expect(mails_of { save("status", deficiency_report_status_id: open_status.id) }).to be_empty
      expect(report.reload.status_changed_at).to be < 1.week.ago
    end

    it "names the recipients of the emails before saving" do
      Setting["deficiency_reports.send_feedback_form_link"] = "active"
      watch(watcher)
      watch(manager)
      done_status

      open_form("status")

      expect(choice("Open")).to have_css "input[checked]"
      expect(hint_of("Open")).to be_nil
      hint = hint_of("Done")
      expect(hint).to include text_of("edit.email_hint",
                                      names: [report.author.name, watcher.name].to_sentence)
      expect(hint).to include text_of("edit.feedback_form_hint", name: report.author.name)
    end

    it "keeps the form open for a status that is gone" do
      save("status", deficiency_report_status_id: DeficiencyReport::Status.maximum(:id).to_i + 100)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_css "turbo-frame#adm_list_dialog .kern-alert--danger",
                               text: text_of("edit.choice_missing")
      expect(report.reload.status).to eq open_status
    end
  end

  describe "the category" do
    let(:roads) { create(:deficiency_report_category, name: "Roads") }
    let(:parks) { create(:deficiency_report_category, name: "Parks") }
    let!(:potholes) { create(:deficiency_report_subcategory, category: roads, name: "Potholes") }
    let!(:benches) { create(:deficiency_report_subcategory, category: parks, name: "Benches") }

    before { report.update!(category: roads, subcategory: potholes) }

    it "offers every subcategory with its category" do
      open_form("category")

      expect(choice("Roads")).to have_css "input[checked]"
      expect(choice("Potholes")["data-category-id"]).to eq roads.id.to_s
      expect(choice("Potholes")).to have_css "input[checked]"
      expect(choice("Benches")["data-category-id"]).to eq parks.id.to_s
    end

    it "is saved together with a subcategory, without an email" do
      mails = mails_of do
        save("category", deficiency_report_category_id: parks.id,
                         deficiency_report_subcategory_id: benches.id)
      end

      expect(report.reload).to have_attributes(category: parks, subcategory: benches)
      expect(mails).to be_empty
      expect(response.body).to include "Benches"
    end

    it "drops a subcategory of the old category" do
      save("category", deficiency_report_category_id: parks.id, deficiency_report_subcategory_id: potholes.id)

      expect(report.reload).to have_attributes(category: parks, subcategory: nil)
      expect(response.body).not_to include "Potholes"
    end

    it "cannot be emptied" do
      save("category", deficiency_report_category_id: "", deficiency_report_subcategory_id: "")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_css "turbo-frame#adm_list_dialog .kern-alert--danger"
      expect(report.reload.category).to eq roads
    end
  end

  describe "the intake channel" do
    let!(:phone) { create(:deficiency_report_intake_channel, name: "Phone") }

    before { Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"] = "active" }

    it "offers a filter only for a list too long to scan" do
      open_form("intake_channel")
      expect(choice("Phone")).to have_css "input[checked]"
      expect(choice(text_of("edit.no_intake_channel"))).to have_css "input[value='']"
      expect(page).to have_no_css "input[type=search]"

      8.times { |index| create(:deficiency_report_intake_channel, name: "Channel #{index}") }
      open_form("intake_channel")
      expect(page).to have_css "input[type=search]:not([name])"
    end

    it "is saved without an email" do
      expect(mails_of { save("intake_channel", deficiency_report_intake_channel_id: phone.id) }).to be_empty
      expect(report.reload.intake_channel).to eq phone
      expect(response.body).to include "Phone"
    end
  end

  describe "the responsible" do
    let(:group) do
      create(:deficiency_report_officer_group, name: "Building yard", default_email: "yard@example.org")
    end

    before { create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group) }

    it "sends the same emails as the report page, for a person and for a group" do
      watch(watcher)
      watch(officer.user)

      ["Officer:#{officer.id}", "OfficerGroup:#{group.id}"].each do |responsible|
        from_list = mails_of { save("responsible", responsible: responsible) }
        expect(report.reload.assigned_at).to be_within(1.minute).of(Time.current)
        report.update!(responsible: nil)
        from_page = mails_of { save_on_page(responsible: responsible) }
        report.reload.update!(responsible: nil)

        expect(from_list.size).to be >= 2
        expect(from_list).to eq from_page
      end
    end

    it "names the recipients of the emails before saving" do
      watch(watcher)
      report.update!(responsible: colleague)

      open_form("responsible")

      expect(hint_of(colleague.name)).to be_nil
      expect(hint_of(officer.name))
        .to eq text_of("edit.email_hint", names: [officer.name, watcher.name].to_sentence)
      expect(hint_of(text_of("edit.no_responsible"))).to eq text_of("edit.email_hint", names: watcher.name)

      Setting["deficiency_reports.officer_groups_only_for_assignment"] = "active"
      open_form("responsible")

      expect(hint_of("Building yard"))
        .to eq text_of("edit.email_hint",
                       names: ["Building yard (yard@example.org)", watcher.name].to_sentence)
      expect(page).to have_no_css "input[value='Officer:#{officer.id}']"
    end

    it "lists several recipients in German without a comma in front of the last one" do
      manager.update!(locale: "de")
      watch(watcher)
      create(:deficiency_report_officer_group_assignment, officer: colleague, officer_group: group)

      get edit_adm_deficiency_reports_deficiency_report_values_path(report, part: "responsible"),
          params: { locale: "de" }, headers: frame

      hint = hint_of("Building yard")
      expect(hint).to match(/, .+ und #{Regexp.escape(watcher.name)}\.\z/)
      expect(hint).not_to include ", und"
    end

    it "can be emptied" do
      report.update!(responsible: officer)

      save("responsible", responsible: "")

      expect(report.reload.responsible).to be_nil
    end

    it "takes nobody who is not offered" do
      Setting["deficiency_reports.officer_groups_only_for_assignment"] = "active"

      ["Officer:#{officer.id}", "OfficerGroup:0", "User:#{watcher.id}"].each do |responsible|
        save("responsible", responsible: responsible)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(report.reload.responsible).to be_nil
      end
    end
  end

  describe "for an officer" do
    before do
      Setting["deficiency_reports.admins_must_assign_officer"] = "active"
      Setting["deficiency_reports.officers_see_all_reports"] = "active"
      report.update!(responsible: officer)
      login_as(officer.user)
    end

    it "offers the pencils only for reports the officer may edit" do
      expect(pencils).to include "status"

      report.update!(responsible: colleague)
      get adm_deficiency_reports_deficiency_reports_list_path(assignment_scope: ["all"])

      expect(page).to have_css "#deficiency_report_#{report.id}"
      expect(page).to have_no_css "a.adm-table-people__edit"
    end

    it "refuses reports of others and says so in the dialog" do
      report.update!(responsible: colleague)

      open_form("status")
      expect(response).to have_http_status(:forbidden)
      expect(page).to have_css "turbo-frame#adm_list_dialog .kern-alert", text: text_of("not_allowed.text")

      save("status", deficiency_report_status_id: done_status.id)
      expect(response).to have_http_status(:forbidden)
      expect(report.reload.status).to eq open_status

      patch adm_deficiency_reports_deficiency_report_values_path(report, part: "status"),
            params: { deficiency_report: { deficiency_report_status_id: done_status.id }}
      expect(response).to redirect_to adm_deficiency_reports_root_path
      expect(report.reload.status).to eq open_status
    end

    it "takes the pencils away once the report is handed over" do
      open_form("responsible")
      expect(page).to have_text text_of("edit.handover_hint")

      save("responsible", responsible: "Officer:#{colleague.id}")

      expect(response.body).to include("action=\"replace\" target=\"deficiency_report_#{report.id}\"",
                                       CGI.escapeHTML(text_of("handed_over.readable", title: report.title)))
      expect(response.body).not_to include "adm-table-people__edit"
    end

    it "takes the report off the list when the officer may no longer read it" do
      Setting["deficiency_reports.officers_see_all_reports"] = ""

      save("responsible", responsible: "Officer:#{colleague.id}")

      expect(response.body).to include("action=\"remove\" target=\"deficiency_report_#{report.id}\"",
                                       CGI.escapeHTML(text_of("handed_over.gone", title: report.title)))
    end
  end

  it "is closed to everybody else" do
    login_as(watcher)

    save("status", deficiency_report_status_id: done_status.id)

    expect(response).to have_http_status(:forbidden)
    expect(report.reload.status).to eq open_status
  end
end
