require "rails_helper"

describe "Adm formular follow-up letters", type: :request do
  let(:phase) { create(:formular_phase) }
  let(:projekt) { phase.projekt }
  let(:formular) { phase.formular }
  let(:actor) { create(:administrator).user }
  let(:emails_path) { formular_follow_up_emails_adm_projekts_phase_path(phase) }
  let!(:email_field) do
    formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ActionMailer::Base.deliveries.clear
    login_as(actor)
  end

  def answer_with(email)
    formular.formular_answers.create!(answers: { email_field.key => email })
  end

  def draft_letter
    FormularFollowUpLetter.create!(formular: formular, subject: "Your opinion", body: "Please add details")
  end

  def add_recipient(letter, answer)
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer)
  end

  def send_letter(letter)
    post send_emails_adm_projekts_phase_formular_follow_up_letter_path(phase, letter)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "creating a letter" do
    it "adds an empty draft and opens it for editing" do
      expect { post adm_projekts_phase_formular_follow_up_letters_path(phase) }
        .to change { formular.formular_follow_up_letters.count }.by(1)

      letter = formular.formular_follow_up_letters.last
      expect(response).to redirect_to edit_adm_projekts_phase_formular_follow_up_letter_path(phase, letter)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_follow_up_letters.create.success")
      expect(letter).to be_draft
      expect(letter.subject).to be_nil
      expect(letter.body).to be_nil
    end
  end

  describe "updating a letter" do
    let!(:letter) { draft_letter }
    let!(:anna) { answer_with("anna@consul.dev") }
    let!(:ben) { answer_with("ben@consul.dev") }
    let(:edit_path) { edit_adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }

    def update_letter(attributes, **other_params)
      patch adm_projekts_phase_formular_follow_up_letter_path(phase, letter),
            params: { formular_follow_up_letter: attributes, **other_params }
    end

    def choose(*answers, shown: answers)
      { shown_answer_ids: shown.map(&:id), chosen_answer_ids: answers.map(&:id) }
    end

    it "saves subject, body and the button setting" do
      update_letter({ subject: "A short question", body: "Could you tell us more?", show_follow_up_button: "1" })

      expect(response).to redirect_to emails_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_follow_up_letters.update.success")
      expect(letter.reload).to have_attributes(subject: "A short question", body: "Could you tell us more?",
                                               show_follow_up_button: true)
    end

    it "adds the chosen answers of the formular as recipients with their email and a token" do
      update_letter(choose(anna, ben))

      recipients = letter.reload.recipients
      expect(recipients.map(&:email)).to match_array %w[anna@consul.dev ben@consul.dev]
      expect(recipients.map(&:subscription_token)).to all(be_present)
    end

    it "saves the choice of the page it shows and keeps the choices on other pages" do
      carl = answer_with("carl@consul.dev")
      add_recipient(letter, anna)
      add_recipient(letter, carl)

      update_letter(choose(ben, shown: [anna, ben]))

      expect(letter.reload.recipients.map(&:formular_answer)).to match_array [ben, carl]
    end

    it "pages the answers and saves the page it leaves before showing the next one" do
      stub_const("Adm::Projekts::FormularFollowUpLettersController::RECIPIENTS_PER_PAGE", 1)

      update_letter(choose(anna), page: 2)

      expect(response).to redirect_to edit_adm_projekts_phase_formular_follow_up_letter_path(phase, letter, page: 2)
      expect(letter.reload.recipients.map(&:formular_answer)).to eq [anna]

      get edit_adm_projekts_phase_formular_follow_up_letter_path(phase, letter, page: 2)

      expect(response.body).to include "recipient_answer_#{ben.id}"
      expect(response.body).not_to include "recipient_answer_#{anna.id}"
    end

    it "chooses every answer of the formular at once and clears them again" do
      update_letter({ subject: "Your opinion" }, recipient_selection: "all")

      expect(response).to redirect_to edit_path
      expect(letter.reload.recipients.map(&:formular_answer)).to match_array [anna, ben]

      update_letter({ subject: "Your opinion" }, recipient_selection: "none")

      expect(letter.reload.recipients).to be_empty
    end

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }
      let(:other_formular) { create(:formular_phase).formular }
      let!(:outsider) do
        field = other_formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
        other_formular.formular_answers.create!(answers: { field.key => "outsider@consul.dev" })
      end

      it "refuses answers of another formular as recipients, also sent along by hand" do
        update_letter(choose(anna, outsider))

        expect(letter.reload.recipients.map(&:formular_answer)).to eq [anna]
        expect { send_letter(letter) }.to change { ActionMailer::Base.deliveries.size }.by(1)
        expect(ActionMailer::Base.deliveries.last.to).to eq ["anna@consul.dev"]
      end

      it "saves the chosen answers of the letter's own formular and mails them" do
        update_letter(choose(anna, ben))

        expect(letter.reload.recipients.map(&:formular_answer)).to match_array [anna, ben]
        expect { send_letter(letter) }.to change { ActionMailer::Base.deliveries.size }.by(2)
      end
    end
  end

  describe "sending a letter" do
    let!(:letter) { draft_letter }

    before do
      add_recipient(letter, answer_with("anna@consul.dev"))
      add_recipient(letter, formular.formular_answers.create!(answers: {}))
    end

    it "marks the letter as sent and mails the recipients that have an address" do
      expect { send_letter(letter) }.to change { ActionMailer::Base.deliveries.size }.by(1)

      mail = ActionMailer::Base.deliveries.last
      expect(response).to redirect_to emails_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_follow_up_letters.send_emails.success", count: 1)
      expect(mail.to).to eq ["anna@consul.dev"]
      expect(mail.subject).to eq "Your opinion"
      expect(letter.reload.sent_at).to eq Time.zone.today
      expect(letter.email_activities.pluck(:email)).to eq ["anna@consul.dev"]
    end

    it "refuses to send a letter that was already sent" do
      send_letter(letter)
      letter.update!(sent_at: 3.days.ago.to_date)

      expect { send_letter(letter) }.not_to change { ActionMailer::Base.deliveries.size }

      expect(response).to redirect_to emails_path
      expect(flash[:alert]).to eq I18n.t("adm.projekts.formular_follow_up_letters.undeliverable_reasons.already_sent")
      expect(letter.reload.sent_at).to eq 3.days.ago.to_date
      expect(letter.email_activities.pluck(:email)).to eq ["anna@consul.dev"]
    end
  end

  describe "sending a letter nobody would receive" do
    let!(:letter) { draft_letter }

    it "refuses it and keeps it a draft when the formular sends no confirmation e-mail" do
      email_field.update!(email_for_confirmation: "0")
      add_recipient(letter, answer_with("anna@consul.dev"))

      expect { send_letter(letter) }.not_to change { ActionMailer::Base.deliveries.size }

      expect(response).to redirect_to emails_path
      expect(flash[:alert]).to eq I18n.t("adm.projekts.formular_follow_up_letters.undeliverable_reasons.no_confirmation_field")
      expect(letter.reload).to be_draft
      expect(letter.email_activities).to be_empty
    end
  end

  describe "the list of letters" do
    let!(:letter) { draft_letter }
    let(:send_path) { send_emails_adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }

    def letter_row
      Nokogiri::HTML(response.body).at_css("#formular_follow_up_letter_#{letter.id}")
    end

    def recipients_cell
      letter_row.css("td")[1].text.squish
    end

    it "counts the recipients the letter reaches, as many as sending it mails" do
      add_recipient(letter, answer_with("anna@consul.dev"))
      add_recipient(letter, formular.formular_answers.create!(answers: {}))

      get emails_path

      expect(recipients_cell).to start_with "1 "
      expect(letter_row.to_html).to include send_path
      expect { send_letter(letter) }.to change { ActionMailer::Base.deliveries.size }.by(1)
    end

    it "offers no sending and names the reason when nobody would receive the letter" do
      email_field.update!(email_for_confirmation: "0")
      add_recipient(letter, answer_with("anna@consul.dev"))

      get emails_path

      expect(recipients_cell).to start_with "0"
      expect(letter_row.to_html).not_to include send_path
      expect(letter_row.text).to include I18n.t("adm.projekts.formular_follow_up_letters.undeliverable_reasons.no_confirmation_field")
    end

    it "picks up the addresses of a confirmation field ticked after the answers were chosen" do
      email_field.update!(email_for_confirmation: "0")
      add_recipient(letter, answer_with("anna@consul.dev"))
      email_field.update!(email_for_confirmation: "1")

      get emails_path

      expect(recipients_cell).to eq "1"
      expect { send_letter(letter) }.to change { ActionMailer::Base.deliveries.size }.by(1)
    end

    it "offers deleting a draft but not a letter that was sent" do
      get emails_path

      expect(letter_row.at_css("a[data-turbo-method='delete']")).to be_present

      add_recipient(letter, answer_with("anna@consul.dev"))
      send_letter(letter)
      get emails_path

      expect(letter_row.at_css("a[data-turbo-method='delete']")).to be_nil
    end
  end

  describe "the recipient choice" do
    let!(:letter) { draft_letter }

    it "shows the address the letter goes to, not the account of the submitter" do
      formular.formular_answers.create!(
        answers: { email_field.key => "anna@consul.dev" },
        original_submitter_email: "account@consul.dev"
      )

      get edit_adm_projekts_phase_formular_follow_up_letter_path(phase, letter)

      expect(response.body).to include "anna@consul.dev"
      expect(response.body).not_to include "account@consul.dev"
    end
  end

  describe "deleting a letter" do
    let!(:letter) { draft_letter }

    it "removes a letter that was never sent together with its recipients" do
      add_recipient(letter, answer_with("anna@consul.dev"))

      expect { delete adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }
        .to change(FormularFollowUpLetter, :count).by(-1)
        .and change(FormularFollowUpLetterRecipient, :count).by(-1)

      expect(response).to redirect_to emails_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.formular_follow_up_letters.destroy.success")
    end

    it "cannot remove a letter that was sent" do
      letter.update!(sent_at: Time.zone.today)
      EmailActivity.log("anna@consul.dev", letter)

      # pins today's behaviour: destroy! raises instead of redirecting with a message
      expect { delete adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }
        .to raise_error(ActiveRecord::RecordNotDestroyed)

      expect(FormularFollowUpLetter.exists?(letter.id)).to be true
    end
  end

  describe "access" do
    let!(:letter) { draft_letter }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a letter" do
        expect { delete adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }
          .to change(FormularFollowUpLetter, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { delete adm_projekts_phase_formular_follow_up_letter_path(phase, letter) }
          .not_to change(FormularFollowUpLetter, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { send_letter(letter) }.not_to change { ActionMailer::Base.deliveries.size }

        expect(response).to redirect_to root_path
        expect(letter.reload).to be_draft
      end
    end
  end
end
