require "rails_helper"

describe "Reminder of a saved draft", :saved_drafts do
  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "about #{name}" do
      let(:phase) { draft_phase_for(kind, ends_on: Date.new(2099, 5, 16)) }
      let(:draft) { saved_draft(phase, title: "Bank am <Fluss>") }
      let(:mail) { Mailer.draft_reminder(draft) }
      let(:path) do
        next "/proposals/#{draft.to_param}/edit_draft" if kind == :proposal

        "/budgets/#{draft.budget.to_param}/investments/#{draft.to_param}/edit_draft"
      end

      it "names the draft, its project and the last day in both parts and links to the form" do
        expect(mail.to).to eq [draft.author.email]
        expect(mail.subject).to eq I18n.t("mailers.draft_reminder.subject")

        [mail.text_part.decoded, CGI.unescapeHTML(mail.html_part.decoded)].each do |body|
          expect(body).to include("Bank am <Fluss>", phase.projekt.name)
          expect(body).to include(phase.submission_deadline_label, path)
        end
      end

      it "uses the text the administration wrote for the phase" do
        SiteCustomization::EmailTemplate.create!(
          projekt_phase: phase, mailer_class: "Mailer", mailer_action: "draft_reminder", locale: I18n.locale,
          subject: "Noch bis {{ deadline }}", body: "<p>{{ draft_title }}: {{ draft_url }}</p>"
        )

        expect(mail.subject).to eq "Noch bis #{phase.submission_deadline_label}"
        expect(mail.body.encoded).to include path
      end
    end
  end
end
