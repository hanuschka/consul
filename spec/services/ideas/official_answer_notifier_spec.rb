require "rails_helper"

describe Ideas::OfficialAnswerNotifier do
  include ActiveJob::TestHelper

  let(:idea) { create(:idea) }

  def save(attributes)
    described_class.call(idea) { idea.update(attributes) }
  end

  it "mails the author once when the idea gets its first answer" do
    saved = nil

    expect { saved = save(official_answer: "<p>We will build it</p>") }
      .to have_enqueued_mail(IdeaMailer, :notify_author_about_official_answer).with(idea).once

    expect(saved).to be true
  end

  it "mails once when one save writes the first answer in several languages" do
    translations = idea.translations.to_h { [it.locale.to_s, it] }
    attributes = { translations_attributes: [
      { id: translations["en"].id, locale: "en", official_answer: "<p>We will build it</p>" },
      { locale: "de", title: "Bänke", description: "Im Park", official_answer: "<p>Wird gebaut</p>" }
    ]}

    expect { save(attributes) }
      .to have_enqueued_mail(IdeaMailer, :notify_author_about_official_answer).once
  end

  it "mails nobody when an answer the idea already has is changed" do
    idea.update!(official_answer: "<p>We will build it</p>")

    expect { save(official_answer: "<p>We will build it next year</p>") }.not_to have_enqueued_mail
  end

  it "mails nobody when the save leaves the idea without an answer" do
    expect { save(timeframe: 30) }.not_to have_enqueued_mail
  end

  it "mails nobody when the save fails" do
    expect { save(official_answer: "<p>We will build it</p>", timeframe: -1) }.not_to have_enqueued_mail

    expect(idea.reload.official_answer).to be_blank
  end

  it "mails nobody while the email is switched off" do
    set_setting("ideas.email_on_official_answer", nil)

    expect { save(official_answer: "<p>We will build it</p>") }.not_to have_enqueued_mail
  end

  it "mails nobody when the author has no address" do
    idea.author.update_columns(email: nil)

    expect { save(official_answer: "<p>We will build it</p>") }.not_to have_enqueued_mail
  end
end
