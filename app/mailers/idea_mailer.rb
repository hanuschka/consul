class IdeaMailer < ApplicationMailer
  include CustomizableEmail

  helper TextWithLinksHelper
  helper :mailer

  after_action :prevent_delivery_to_placeholder_address, only: :notify_author_about_official_answer

  def notify_officer(idea, officer)
    @idea = idea
    @idea_officer = officer
    return if @idea.blank? || @idea_officer.blank?

    subject = t("custom.ideas.mailers.notify_officer.subject",
                identifier: "#{@idea.id}: #{@idea.title.first(50)}")
    @email_to = @idea_officer.email

    with_user(@idea_officer.user) do
      mail(to: @email_to, subject: subject)
    end
  end

  def notify_author_about_official_answer(idea)
    @idea = idea
    @author = idea.author
    @email_to = @author.email

    with_user(@author) do
      mail_with_custom_template(
        nil,
        {
          "username" => @author.username,
          "recipient_greeting" => @author.recipient_greeting,
          "idea_title" => @idea.title,
          "official_answer" => @idea.official_answer_in_any_language,
          "idea_url" => idea_url(@idea)
        },
        to: @email_to,
        default_subject: t("custom.ideas.mailers.notify_author_about_official_answer.subject")
      )
    end
  end

  private

    def with_user(user)
      I18n.with_locale(user.locale) do
        yield
      end
    end

    def prevent_delivery_to_placeholder_address
      if @email_to.blank? || @email_to.include?("@example.com")
        mail.perform_deliveries = false
      end
    end
end
