require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

# Every email a new Anliegen sends on submission, from the citizen form and from the /adm form.
# Both go through DeficiencyReports::SubmissionNotificationService.
describe "Anliegen submission emails", type: :request do
  include ActiveJob::TestHelper

  let(:officer) { create(:deficiency_report_officer) }
  let(:colleague) { create(:deficiency_report_officer) }
  let(:category) { create(:deficiency_report_category, default_responsible: officer) }
  let(:administrator) do
    create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: true)).user
  end
  let(:silent_administrator) do
    create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: false)).user
  end
  let(:manager) { create(:deficiency_report_manager).user }
  let(:map_location_attributes) do
    { latitude: 50.7956, longitude: 7.2044, zoom: 12, rendering_library: "leaflet" }
  end

  before do
    create(:deficiency_report_status)
    allow(Geocoder).to receive(:search).and_return([])
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def group_with(*officers, default_email: nil)
    group = create(:deficiency_report_officer_group, default_email: default_email)
    officers.each do |member|
      create(:deficiency_report_officer_group_assignment, officer: member, officer_group: group)
    end
    group
  end

  def category_for(responsible)
    create(:deficiency_report_category, default_responsible: responsible)
  end

  describe "a citizen submits the form" do
    let(:citizen) { create(:user) }

    before do
      set_setting("process.deficiency_reports", true)
      set_setting("deficiency_reports.show_create_report_button", true)
      login_as(citizen)
    end

    def submit(report_category = category)
      post deficiency_reports_path, params: {
        deficiency_report: {
          deficiency_report_category_id: report_category.id,
          resource_terms: "1",
          translations_attributes: {
            "0" => { locale: "en", title: "Pothole on Main Street", description: "It gets deeper." }
          },
          map_location_attributes: map_location_attributes
        }
      }
    end

    it "mails the confirmation to the citizen and the officer mail to the default officer" do
      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
        .with(an_object_having_attributes(author_id: citizen.id))
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
        .with(an_object_having_attributes(author_id: citizen.id), officer)

      report = DeficiencyReport.last
      expect(report.responsible).to eq officer
      expect(response).to redirect_to(deficiency_report_path(report))
    end

    it "mails administrators only with their switch on, and every Anliegen manager" do
      administrator
      silent_administrator
      manager

      expect { submit }
        .to have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report)
        .with(administrator.id, anything)
        .and have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report).with(manager.id, anything)
        .and not_have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report)
        .with(silent_administrator.id, anything)
    end

    it "mails no officer and no group when the category has no default responsible" do
      expect { submit(create(:deficiency_report_category)) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)

      expect(DeficiencyReport.last.responsible).to be_nil
    end

    it "mails every member of a default group without a group address, and no group address" do
      expect { submit(category_for(group_with(officer, colleague))) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(anything, officer)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(anything, colleague)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
    end

    it "mails the group address and every member while groups are not only used for assignment" do
      group = group_with(officer, colleague, default_email: "tiefbau@example.org")

      expect { submit(category_for(group)) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).twice

      expect(DeficiencyReport.last.responsible).to eq group
    end

    it "mails only the group address when groups are only used for assignment" do
      set_setting("deficiency_reports.officer_groups_only_for_assignment", true)
      group = group_with(officer, colleague, default_email: "tiefbau@example.org")

      expect { submit(category_for(group)) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_officer)

      expect(DeficiencyReport.last.responsible).to eq group
    end

    it "sends nothing while the submit button is switched off" do
      set_setting("deficiency_reports.show_create_report_button", false)
      administrator

      expect { submit }
        .to not_have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
        .and not_have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report)

      expect(DeficiencyReport.count).to eq 0
      expect(response).to redirect_to(deficiency_reports_path)
    end
  end

  describe "a staff member records an Anliegen in /adm" do
    before { login_as(manager) }

    def record(report_category = category, **on_behalf_of_attributes)
      post adm_deficiency_reports_deficiency_reports_path, params: {
        deficiency_report: {
          title: "Broken street lamp",
          description: "A resident called about a lamp that stays dark.",
          deficiency_report_category_id: report_category.id,
          map_location_attributes: map_location_attributes
        }.merge(on_behalf_of_attributes)
      }
    end

    it "mails the responsible officer but sends no confirmation without a reporter address" do
      expect { record }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(anything, officer)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)

      report = DeficiencyReport.last
      expect(report.author).to eq manager
      expect(report.recorded_by).to eq manager
      expect(response).to redirect_to(adm_deficiency_reports_deficiency_report_path(report))
    end

    it "sends the confirmation to the account linked to the reporter address" do
      expect { record(on_behalf_of: "Erika Mustermann", on_behalf_of_email: "erika@consul.test") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)

      expect(DeficiencyReport.last.author.email).to eq "erika@consul.test"
    end

    it "mails the group address and the members of a responsible officer group" do
      group = group_with(officer, default_email: "tiefbau@example.org")

      expect { record(category_for(group)) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(anything, officer)
    end

    it "sends no group mail for a group without a group address" do
      expect { record(category_for(group_with(officer))) }
        .to not_have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
        .and change(DeficiencyReport, :count).by(1)
    end

    # pins today's behaviour: the staff member who records the Anliegen is not left out of the
    # staff mail (notification_services/new_deficiency_report_notifier.rb:17)
    it "also sends the new Anliegen mail to the manager who recorded it" do
      expect { record }
        .to have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report).with(manager.id, anything)
    end
  end
end
