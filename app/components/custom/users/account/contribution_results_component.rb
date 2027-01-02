# The phases in which the owner of the account can see what became of their contributions.
class Users::Account::ContributionResultsComponent < ApplicationComponent
  def initialize(user:)
    @user = user
  end

  def render?
    results.any?
  end

  def results
    @results ||= EvaluationStatements::OwnContributions.all_of(@user)
  end
end
