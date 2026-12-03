require "rails_helper"

describe Mailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  def customize(action, subject: nil, body: nil, locale: I18n.default_locale)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: nil, mailer_class: "Mailer", mailer_action: action,
      locale: locale, subject: subject, body: body
    )
  end

  let(:user) { create(:user, username: "Anna") }

  describe "#csv_download_ready" do
    let(:url) { "https://downloads.beispiel.de/export.csv" }
    let(:email) { Mailer.csv_download_ready(user, url) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.csv_download_ready.subject")
    end

    it "greets the user and contains the download link" do
      expect(html_of(email)).to include(user.recipient_greeting)
      expect(html_of(email)).to include(%(href="#{url}"))
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("csv_download_ready", subject: "Export fuer {{ username }}",
                                      body: "<p>{{ recipient_greeting }} {{ download_url }}</p>")

      expect(email.subject).to eq "Export fuer Anna"
      expect(html_of(email)).to include(url)
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#file_ready" do
    let(:file) do
      Tempfile.new(["export", ".csv"]).tap do |tempfile|
        tempfile.write("name;ort\nAnna;Muenchen\n")
        tempfile.close
      end
    end
    let(:email) { Mailer.file_ready(user, "export.csv", file.path) }

    after { file.unlink }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.file_ready.subject")
    end

    it "attaches the file under the given name" do
      expect(email.attachments.size).to eq 1
      expect(email.attachments.first.filename).to eq "export.csv"
      expect(email.attachments.first.body.decoded).to include("Anna;Muenchen")
    end

    it "greets the user in the body" do
      expect(html_of(email)).to include(user.recipient_greeting)
    end

    it "keeps the attachment when the administrators customized the text" do
      customize("file_ready", subject: "Datei fuer {{ username }}", body: "<p>Anbei {{ file_name }}</p>")

      expect(email.subject).to eq "Datei fuer Anna"
      expect(html_of(email)).to include("Anbei export.csv")
      expect(email.attachments.first.filename).to eq "export.csv"
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#customizable_test_email" do
    let(:email) do
      Mailer.customizable_test_email("test@beispiel.de", "Betreff Test",
                                     "<p>Hallo <strong>Welt</strong></p><script>boese()</script>")
    end

    it "goes to the given address with the given subject" do
      expect(email.to).to eq ["test@beispiel.de"]
      expect(email.subject).to eq "Betreff Test"
    end

    it "shows the subject as heading and the body with the allowed markup" do
      body = html_of(email)

      expect(body).to include("<h1")
      expect(body).to include("Betreff Test")
      expect(body).to include("<strong>Welt</strong>")
    end

    it "removes scripts from the body" do
      expect(html_of(email)).not_to include("<script")
    end

    it "is not delivered to an @example.com address" do
      mail = Mailer.customizable_test_email("test@example.com", "Betreff", "<p>Text</p>")

      expect { mail.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#custom_mail" do
    let(:text) { 'Es gibt <a href="https://beispiel.de">News</a>' }
    let(:email) { Mailer.custom_mail(user, "Neues aus dem Projekt", text) }

    it "goes to the recipient with the title as subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq "Neues aus dem Projekt"
    end

    it "shows title and text" do
      body = html_of(email)

      expect(body).to include("Neues aus dem Projekt")
      expect(body).to include('href="https://beispiel.de"')
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end
