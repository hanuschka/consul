require "rails_helper"

describe "Emails to the staff about comments on a text passage", type: :request do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:phase) do
    create(:projekt_phase, type: "ProjektPhase::LegislationPhase", projekt: projekt,
                           active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:process) { Legislation::Process.create!(title: "Draft statute", projekt_phase: phase) }
  let(:draft_version) do
    process.draft_versions.create!(title: "Version 1", body: "The text", status: "published")
  end
  let(:commenter) { create(:administrator).user }
  let!(:notified) { create(:administrator, user: create(:user, adm_email_on_new_comment: true)).user }
  let!(:silent) { create(:administrator, user: create(:user, adm_email_on_new_comment: false)).user }

  before { login_as(commenter) }

  def mark_passage(text: "This sentence is unclear")
    post legislation_process_draft_version_annotations_path(process, draft_version), params: {
      legislation_annotation: {
        quote: "The text", text: text,
        ranges: [{ start: "/p[1]", startOffset: 0, end: "/p[1]", endOffset: 8 }]
      }
    }
  end

  def contribution_mail(to:)
    have_enqueued_mail(NotificationServiceMailer, :new_contribution_comment).with(to.id, anything)
  end

  describe "marking a passage" do
    it "mails the administrators who switched on emails for new comments" do
      expect { mark_passage }.to contribution_mail(to: notified)

      expect(Legislation::Annotation.last.comments.map(&:body)).to eq ["This sentence is unclear"]
    end

    it "does not mail administrators who left the switch off" do
      expect { mark_passage }.not_to contribution_mail(to: silent)
    end

    it "does not send the email for comments in a comment phase" do
      expect { mark_passage }.not_to have_enqueued_mail(NotificationServiceMailer, :new_comment)
    end

    # pins today's behaviour: a second remark on the very same passage is saved as a comment without the email
    it "sends nothing for a second remark on the same passage" do
      mark_passage

      expect { mark_passage(text: "I agree") }.not_to have_enqueued_mail(NotificationServiceMailer)

      expect(Legislation::Annotation.last.comments.map(&:body)).to include "I agree"
    end
  end

  describe "commenting on a marked passage" do
    let!(:annotation) do
      draft_version.annotations.create!(
        author: create(:user), quote: "The text", text: "This sentence is unclear",
        ranges: [{ "start" => "/p[1]", "startOffset" => 0, "end" => "/p[1]", "endOffset" => 8 }],
        range_start: "/p[1]", range_start_offset: 0, range_end: "/p[1]", range_end_offset: 8
      )
    end

    def comment_on_passage(body: "Good point")
      post legislation_process_draft_version_annotation_new_comment_path(process, draft_version, annotation),
           xhr: true, params: { comment: { body: body }}
    end

    it "mails the administrators who switched on emails for new comments" do
      expect { comment_on_passage }.to contribution_mail(to: notified)

      expect(annotation.comments.map(&:body)).to include "Good point"
    end

    it "does not mail administrators who left the switch off" do
      expect { comment_on_passage }.not_to contribution_mail(to: silent)
    end

    it "does not send the email for comments in a comment phase" do
      expect { comment_on_passage }.not_to have_enqueued_mail(NotificationServiceMailer, :new_comment)
    end

    it "sends nothing when the comment is not saved" do
      expect { comment_on_passage(body: "") }.not_to have_enqueued_mail(NotificationServiceMailer)
    end
  end
end
