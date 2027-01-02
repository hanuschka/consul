require "rails_helper"

RSpec::Matchers.define_negated_matcher :have_no_enqueued_mail, :have_enqueued_mail

describe "Saving a contribution as a draft", :saved_drafts, type: :request do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:page) { Capybara.string(response.body) }

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def text(key, **options)
    I18n.t("custom.saved_drafts.#{key}", **options)
  end

  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "for #{name}" do
      let(:phase) { draft_phase_for(kind) }
      let(:record_class) { kind == :proposal ? Proposal : Budget::Investment }
      let(:confirmation) { kind == :proposal ? :proposal_created : :budget_investment_created }

      def contribution(kind, title:, description: "", terms: "0", draft: nil)
        translation = { locale: I18n.default_locale, title: title, description: description }
        translation[:id] = draft.translations.first.id if draft
        attributes = { resource_terms: terms, translations_attributes: { "0" => translation }}
        attributes[:projekt_phase_id] = phase.id if kind == :proposal && draft.nil?

        { kind => attributes }
      end

      def collection_path(kind)
        kind == :proposal ? proposals_path : budget_investments_path(phase.budget)
      end

      def form_path(kind)
        return new_proposal_path(projekt_phase_id: phase.id) if kind == :proposal

        new_budget_investment_path(phase.budget)
      end

      def member_path(action, draft)
        return public_send([action, "proposal_path"].compact.join("_"), draft) if draft.is_a?(Proposal)

        public_send([action, "budget_investment_path"].compact.join("_"), draft.budget, draft)
      end

      def save_new(kind, **)
        post collection_path(kind), params: contribution(kind, **).merge(save_as_draft: "1")
      end

      it "keeps a draft with nothing but its title and says until when it can be handed in" do
        expect { save_new(kind, title: "A bench by the river") }
          .to have_no_enqueued_mail(Mailer, confirmation)

        draft = record_class.saved_drafts.sole
        expect(draft).to have_attributes(title: "A bench by the river", author: user, draft: true)
        expect(record_class.count).to eq 0
        expect(response).to redirect_to account_path(anchor: "meine-entwuerfe")
        expect(flash[:notice]).to eq text("saved", deadline: phase.submission_deadline_label)
      end

      it "asks for the title" do
        save_new(kind, title: "")

        expect(record_class.saved_drafts).to be_empty
        expect(page).to have_css(".dt-error-text")
      end

      it "saves no draft while the phase does not offer them" do
        switch_phase_feature(phase, "form.allow_drafts", false)

        save_new(kind, title: "A bench by the river", description: "Somewhere to sit.")

        expect(record_class.unscoped.count).to eq 0
        expect(page).to have_content text("not_offered")
        expect(page).to have_field("#{kind}[translations_attributes][0][title]", with: "A bench by the river")
      end

      it "offers the button in the form only where the phase offers drafts" do
        get form_path(kind)
        expect(page).to have_button(text("save_button"))

        switch_phase_feature(phase, "form.allow_drafts", false)
        get form_path(kind)
        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include "save_as_draft"
      end

      it "is translated when it is handed in, not while it is a draft" do
        allow(Deepl).to receive(:configured?).and_return(true)
        allow_any_instance_of(RemoteTranslation).to receive(:enqueue_remote_translation)
        draft = saved_draft(phase, author: user)

        expect(RemoteTranslation.where(remote_translatable_id: draft.id)).to be_empty

        UserResources::PublishService.call(draft)

        requested = RemoteTranslation.where(remote_translatable_type: record_class.name,
                                            remote_translatable_id: draft.id)
        expected = MachineTranslation.translatable_locales_from(I18n.default_locale)
        expect(requested.pluck(:locale)).to match_array expected.map(&:to_s)
      end

      context "with a saved draft" do
        let!(:draft) { saved_draft(phase, author: user) }

        it "opens in the form with what was written" do
          get member_path(:edit_draft, draft)

          expect(page).to have_field("#{kind}[translations_attributes][0][title]",
with: "A bench by the river")
          expect(response.body).to include "Somewhere to sit."
          expect(page).to have_css("h1", text: text("form_title"))
          expect(page).to have_css("form[action='#{member_path(:submit_draft, draft)}']")
          expect(page).to have_button(text("save_button"))
          expect(page).to have_link(text("back"), href: account_path(anchor: "meine-entwuerfe"))
        end

        it "takes changes without handing it in" do
          patch member_path(:submit_draft, draft),
                params: contribution(kind, title: "Two benches", draft: draft).merge(save_as_draft: "1")

          expect(record_class.saved_drafts.sole.title).to eq "Two benches"
          expect(response).to redirect_to account_path(anchor: "meine-entwuerfe")
        end

        it "is handed in like any other contribution, with the confirmation" do
          expect do
            patch member_path(:submit_draft, draft),
                  params: contribution(kind, title: "Two benches", description: "By the water.",
                                             terms: "1", draft: draft)
          end.to have_enqueued_mail(Mailer, confirmation).once

          entry = record_class.sole
          expect(entry).to have_attributes(title: "Two benches", draft: false, saved_as_draft_at: nil)
          expect(entry.id).to eq draft.id
          expect(record_class.saved_drafts).to be_empty
        end

        it "stays a draft and shows the usual errors when something is missing" do
          expect do
            patch member_path(:submit_draft, draft),
params: contribution(kind, title: "Two benches", draft: draft)
          end.to have_no_enqueued_mail(Mailer, confirmation)

          expect(page).to have_css(".dt-error-text", minimum: 2)
          expect(record_class.saved_drafts.sole.title).to eq "A bench by the river"
        end

        it "keeps the picture until it is handed in" do
          picture = ActiveStorage::Blob.create_and_upload!(
            io: Rails.root.join("spec/fixtures/files/clippy.jpg").open,
            filename: "bench.jpg", content_type: "image/jpeg"
          )
          params = contribution(kind, title: "Two benches", draft: draft).merge(save_as_draft: "1")
          params[kind][:image_attributes] =
            { user_id: user.id, title: "The bench", cached_attachment: picture.signed_id }
          patch member_path(:submit_draft, draft), params: params

          image = record_class.saved_drafts.sole.image
          expect(image.attachment.blob).to eq picture

          get member_path(:edit_draft, draft)
          expect(page).to have_field("#{kind}[image_attributes][id]", with: image.id.to_s, type: :hidden)

          params = contribution(kind, title: "Two benches", description: "By the water.", terms: "1",
draft: draft)
          params[kind][:image_attributes] = { id: image.id, title: "The bench" }
          patch member_path(:submit_draft, draft), params: params

          expect(record_class.sole.image.attachment.blob).to eq picture
        end

        it "can be finished after the phase stopped offering drafts" do
          switch_phase_feature(phase, "form.allow_drafts", false)

          patch member_path(:submit_draft, draft),
                params: contribution(kind, title: "Two benches", draft: draft).merge(save_as_draft: "1")
          expect(record_class.saved_drafts.sole.title).to eq "Two benches"

          patch member_path(:submit_draft, draft),
                params: contribution(kind, title: "Two benches", description: "By the water.",
                                           terms: "1", draft: draft)
          expect(record_class.sole.title).to eq "Two benches"
        end

        it "is not published past its form" do
          patch member_path(:publish_draft, draft)

          expect(record_class.count).to eq 0
          expect(response).to redirect_to member_path(:edit_draft, draft)
        end

        it "is deleted for good" do
          delete member_path(:destroy_draft, draft)

          expect(record_class.unscoped.where(id: draft.id)).to be_empty
          expect(flash[:notice]).to eq text("deleted")
        end

        it "is found by nobody else" do
          administrator = create(:administrator).user

          paths = { edit_draft: :get, submit_draft: :patch, destroy_draft: :delete, nil => :get }

          paths.each do |action, verb|
            login_as(administrator)
            expect { public_send(verb, member_path(action, draft)) }
              .to raise_error(ActiveRecord::RecordNotFound), "#{verb} #{action}"
          end
          expect(record_class.saved_drafts.sole).to eq draft
        end

        it "sends a visitor to the sign-in" do
          logout

          get member_path(:edit_draft, draft)

          expect(response).to redirect_to new_user_session_path
        end

        it "is not handed in after the end of the phase, but keeps what was written" do
          end_submissions(phase, on: Date.yesterday)

          expect do
            patch member_path(:submit_draft, draft),
                  params: contribution(kind, title: "Two benches", description: "By the water.",
                                             terms: "1", draft: draft)
          end.to have_no_enqueued_mail(Mailer, confirmation)

          expect(record_class.count).to eq 0
          expect(record_class.saved_drafts.sole.title).to eq "Two benches"
          expect(response).to redirect_to member_path(:edit_draft, record_class.saved_drafts.sole)
        end

        it "can still be read and deleted long after the end of the phase" do
          end_submissions(phase, on: 2.years.ago.to_date)

          get member_path(:edit_draft, draft)

          expect(response).to have_http_status(:ok)
          expect(page).to have_css("h1", text: "A bench by the river")
          expect(page).to have_content "Somewhere to sit."
          expect(page).to have_content text("show.overdue")
          expect(page).to have_button(text("show.delete"))
          expect(page).not_to have_css("form[action='#{member_path(:submit_draft, draft)}']")

          delete member_path(:destroy_draft, draft)

          expect(record_class.unscoped.where(id: draft.id)).to be_empty
        end

        { "phase" => ->(phase) { phase }, "project" => ->(phase) { phase.projekt }}.each do |place, gone|
          it "stays with its author after its #{place} was removed" do
            path = member_path(:edit_draft, draft)
            gone.call(phase).hide

            get account_path
            section = page.find("#meine-entwuerfe")
            expect(section).to have_link("A bench by the river", href: path)
            expect(section).to have_content text("list.not_submittable")

            get path
            expect(response).to have_http_status(:ok)
            expect(Capybara.string(response.body)).to have_content "Somewhere to sit."

            delete member_path(:destroy_draft, draft)
            expect(record_class.unscoped.where(id: draft.id)).to be_empty
          end
        end

        it "does not count towards the limit of submissions, handing it in does" do
          limit = phase.settings.find_or_initialize_by(key: "option.resource.max_submissions_per_user")
          limit.update!(value: "1")

          get form_path(kind)
          expect(page).to have_button(I18n.t("custom.user_resources.form.submit_button"))

          create(kind, author: user, **draft_place(phase))
          patch member_path(:submit_draft, draft),
                params: contribution(kind, title: "Two benches", description: "By the water.",
                                           terms: "1", draft: draft)

          expect(record_class.count).to eq 1
          expect(record_class.saved_drafts.sole).to eq draft
        end

        it "goes through the similarity check when it is handed in" do
          allow(SimilarContributions::Scopes).to receive(:enabled_for?).and_return(true)
          allow(Ai::Settings).to receive(:ai_available?).and_return(true)

          patch member_path(:submit_draft, draft),
                params: contribution(kind, title: "Two benches", description: "By the water.",
                                           terms: "1", draft: draft)

          expect(record_class.count).to eq 0
          expect(record_class.saved_drafts.sole.similar_contributions_check_status).to be_present
        end
      end
    end
  end

  describe "the account" do
    let(:phase) { draft_phase_for(:proposal) }
    let(:budget_phase) { draft_phase_for(:budget_investment) }

    it "lists the drafts of both kinds, the latest first" do
      travel_to(2.days.ago) { saved_draft(phase, author: user, title: "Older draft") }
      saved_draft(budget_phase, author: user, title: "Newer draft")
      saved_draft(phase, title: "Draft of somebody else")

      get account_path

      titles = page.find("#meine-entwuerfe").all("h3").map { |heading| heading.text.strip }
      expect(titles).to eq ["Newer draft", "Older draft"]
      expect(page.find("#meine-entwuerfe")).to have_content(budget_phase.projekt.name)
    end

    it "has no section without drafts, nor for those the checks park in the background" do
      create(:proposal, author: user, projekt_phase: phase).update_columns(draft: true, published_at: nil)

      get account_path

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include "meine-entwuerfe"
    end

    it "speaks German on a German platform" do
      saved_draft(phase, author: user)

      get account_path(locale: :de)

      expect(page.find("#meine-entwuerfe")).to have_content "Meine Entwürfe"
      expect(page.find("#meine-entwuerfe")).to have_content "Weiter bearbeiten"
    end

    it "keeps an overdue draft and offers no more than reading and deleting" do
      saved_draft(phase, author: user)
      end_submissions(phase, on: 2.years.ago.to_date)

      get account_path

      section = page.find("#meine-entwuerfe")
      expect(section).to have_content text("list.overdue")
      expect(section).to have_link(text("list.view"), exact: false)
      expect(section).to have_button(text("list.delete"), exact: false)
      expect(section).not_to have_link(text("list.submit"), exact: false)
    end
  end

  it "offers no drafts to somebody without an account" do
    logout
    phase = draft_phase_for(:proposal)

    expect { post proposals_path, params: { save_as_draft: "1", proposal: { projekt_phase_id: phase.id }} }
      .not_to change { Proposal.unscoped.count }
  end
end
