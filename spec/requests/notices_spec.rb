require "rails_helper"

# The shared notice of the new design: the summary above a form that came back with errors,
# and the boxes that took its look.
describe "Notices in the new design" do
  def page
    Capybara.string(response.body)
  end

  describe "the summary above a form" do
    let(:author) { create(:user) }
    let(:proposal) { create(:proposal, author: author) }

    before { sign_in(author) }

    # What the form sends when nothing is filled in.
    def retire_without_entries
      translation = proposal.translations.first

      patch retire_proposal_path(proposal), params: { proposal: {
        retired_reason: "",
        translations_attributes: { "0" => { id: translation.id, locale: translation.locale, retired_explanation: "" }}
      }}
    end

    it "says how many entries to check, names them and can take the focus" do
      retire_without_entries

      expect(page).to have_css("#error_explanation.dt-notice.-error.js-error-summary[role='alert'][tabindex='-1']")
      expect(page).to have_css("#error_explanation .dt-notice--title",
                               text: I18n.t("custom.notices.errors_title", count: 3))
      expect(page).to have_css("#error_explanation li[data-error-field='proposal_retired_reason']", count: 2)
      expect(page).to have_no_css("#error_explanation .close-button")
    end

    it "names a translated field by its own name" do
      retire_without_entries

      name = Proposal.translation_class.human_attribute_name(:retired_explanation)

      expect(page).to have_css("#error_explanation li[data-error-attribute='retired_explanation']", text: name)
      expect(page).to have_no_css("#error_explanation li", text: "Translations")
    end
  end

  describe "the page that retires a proposal" do
    it "warns in the shared box" do
      author = create(:user)
      proposal = create(:proposal, author: author)
      sign_in(author)

      get retire_form_proposal_path(proposal)

      expect(page).to have_css(".dt-notice.-warning p", text: I18n.t("proposals.retire_form.warning"))
      expect(page).to have_no_css(".callout")
    end
  end

  describe "the page that deletes an account" do
    it "warns in the shared box" do
      sign_in(create(:user))

      get users_registrations_delete_form_path

      expect(page).to have_css(".dt-notice.-warning p",
                               text: I18n.t("devise_views.users.registrations.delete_form.info"))
    end
  end

  describe "a retired proposal" do
    it "gives the reason in the shared box" do
      proposal = create(:proposal, retired_at: Time.current, retired_reason: "other",
                                   retired_explanation: "Die Stadt hat es selbst gebaut.")

      get proposal_path(proposal)

      expect(page).to have_css(".dt-notice.-info.proposal-retired .dt-notice--title",
                               text: I18n.t("proposals.show.retired_warning"))
      expect(page).to have_css(".dt-notice.proposal-retired p", text: "Die Stadt hat es selbst gebaut.")
    end
  end
end
