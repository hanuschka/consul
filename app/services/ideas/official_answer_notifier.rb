class Ideas::OfficialAnswerNotifier < ApplicationService
  def initialize(idea)
    @idea = idea
  end

  def call
    if Setting["ideas.email_on_official_answer"].blank?
      return yield
    end

    answered_before = official_answer_stored?
    saved = yield

    if saved && !answered_before && official_answer_stored?
      notify_author
    end

    saved
  end

  private

    attr_reader :idea

    def official_answer_stored?
      idea.translations.where.not(official_answer: [nil, ""]).exists?
    end

    def notify_author
      return if idea.author&.email.blank?

      IdeaMailer.notify_author_about_official_answer(idea).deliver_later
    end
end
