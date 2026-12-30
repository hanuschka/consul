# What a citizen sees after "Finish voting": the chosen proposals once more, that they are saved
# and until when they can change. It is the content of a dialog that stands on the page as long
# as the vote runs and is redrawn with every vote (budgets/ballot/lines/_refresh_status.js.erb).
# It writes nothing: every vote was saved when it was given.
class Budgets::Ballot::FinishedComponent < Budgets::Ballot::MineComponent
  DIALOG_ID = "ballot_finished".freeze
  TITLE_ID = "ballot_finished_title".freeze

  def self.offered?(budget)
    budget.projekt_phase&.feature?("resource.show_ballot_finish_button") || false
  end

  def render?
    finish_button?
  end

  private

    # Votes of a person who is not verified yet are kept, but not counted so far.
    def conditional?
      ballot.conditional?
    end

    def finish_words(key, **options)
      t("custom.budgets.ballot_status.finish.#{key}", **options)
    end
end
