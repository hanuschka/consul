load Rails.root.join("app", "models", "community.rb")

class Community < ApplicationRecord
  # The community and the topics of a proposal name the proposal, so they stay
  # closed as long as the proposal itself is hidden from this user.
  def communitable_hidden_from?(user)
    proposal.present? && proposal.pending_acceptance_hidden_from?(user)
  end
end
