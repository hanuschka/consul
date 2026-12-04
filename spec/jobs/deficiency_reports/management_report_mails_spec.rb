require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

# DeficiencyReportMailer#management_report: config/schedule.rb runs the rake task
# deficiency_reports:management_reports every hour. It starts DeficiencyReports::GenerateManagementReportJob
# for each profile that is due, and that job queues one mail with the PDF per recipient.
describe "Anliegen management report emails" do
  include ActiveJob::TestHelper

  def stub_llm_content(content)
    chat = double("chat")
    allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: content.to_json))
    allow(Ai::RubyLlmFactory).to receive(:chat_with_json_output)
      .and_return(double("chat_builder", with_instructions: chat))
  end

  let(:friday_15) { Time.zone.local(2026, 10, 23, 15, 0, 20) }
  let(:officer) { create(:deficiency_report_officer) }
  let!(:profile) do
    create(:deficiency_report_report_profile,
           name: "Mayor", frequency: "weekly", weekday: 5, hour: 15,
           building_blocks: %w[incoming_and_closed],
           recipient_user_ids: [officer.user_id], recipient_emails: ["mayor@example.org"])
  end

  before do
    create(:deficiency_report_status)
    allow(DtApi::Client).to receive(:new).and_raise(StandardError, "no DT API in test")
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    stub_llm_content("sections" => [{ "building_block" => "incoming_and_closed",
                                      "statements" => [{ "text" => "A quiet week.", "report_ids" => [] }] }])
  end

  describe "the hourly rake task" do
    def run_task_at(time)
      travel_to(time) do
        perform_enqueued_jobs(only: DeficiencyReports::GenerateManagementReportJob) do
          task = Rake::Task["deficiency_reports:management_reports"]
          task.reenable
          task.invoke
        end
      end
    end

    it "queues the report for every account and every plain address of a due profile" do
      expect { run_task_at(friday_15) }
        .to have_enqueued_mail(DeficiencyReportMailer, :management_report)
        .with(anything, officer.user.email, officer.user)
        .and have_enqueued_mail(DeficiencyReportMailer, :management_report)
        .with(anything, "mayor@example.org")

      expect(profile.management_reports.last.sent_at).to be_present
    end

    it "sends one mail to an address that is both an account and a plain address" do
      profile.update!(recipient_emails: [officer.user.email.upcase])

      expect { run_task_at(friday_15) }
        .to have_enqueued_mail(DeficiencyReportMailer, :management_report).once
    end

    it "sends nothing outside the hour of the profile" do
      expect { run_task_at(friday_15.change(hour: 14)) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :management_report)

      expect(profile.management_reports).to be_empty
    end

    it "sends nothing for a paused profile" do
      profile.update!(paused: true)

      expect { run_task_at(friday_15) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :management_report)

      expect(profile.management_reports).to be_empty
    end

    it "sends nothing a second time in the same hour" do
      run_task_at(friday_15)

      expect { run_task_at(friday_15 + 20.minutes) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :management_report)

      expect(profile.management_reports.count).to eq 1
    end

    it "sends nothing and marks the report as failed when AI is unavailable" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      expect { run_task_at(friday_15) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :management_report)

      expect(profile.management_reports.last).to be_failed
    end
  end

  describe "the button in /adm", type: :request do
    let(:manager) { create(:deficiency_report_manager).user }

    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
      login_as(manager)
    end

    def generate(**params)
      perform_enqueued_jobs(only: DeficiencyReports::GenerateManagementReportJob) do
        post generate_adm_deficiency_reports_report_profile_path(profile), params: params
      end
    end

    it "queues the report for every recipient right away when sending is chosen" do
      expect { generate(deliver: "1") }
        .to have_enqueued_mail(DeficiencyReportMailer, :management_report).twice

      expect(profile.management_reports.last.sent_at).to be_present
      expect(response).to redirect_to(adm_deficiency_reports_report_profile_path(profile))
    end

    it "creates the report without mailing it otherwise" do
      expect { generate }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :management_report)

      expect(profile.management_reports.last).to be_completed
      expect(profile.management_reports.last.sent_at).to be_nil
    end
  end
end
