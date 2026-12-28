module Adm::ContextedClonesRegeneration
  extend ActiveSupport::Concern

  private

    # Rebuilds the contexted clones of the given questions after a /adm edit, for a
    # sub-question those of its bundle, unless the poll already has voters (regeneration destroys and
    # recreates the clone questions, discarding any votes cast on them). Sets a
    # warning flash when it had to skip, pointing admins to the manual regenerate
    # action. A poll in test mode is rebuilt even when test votes sit on the clones;
    # they go with the clones and the flash says so.
    def regenerate_contexted_clones_for(*questions)
      targets = questions.flatten.compact.filter_map(&:contexted_template).uniq
      return if targets.none?

      votes_discarded = contexted_clone_votes_to_discard?(targets)
      results = targets.map(&:regenerate_contexted_clones_if_safe)

      if results.any? { |regenerated| regenerated == false }
        flash[:alert] = t("adm.projekts.poll_questions.contexted_clones.skipped")
      elsif votes_discarded
        flash[:alert] = t("adm.projekts.poll_questions.contexted_clones.test_votes_discarded")
      end
    end

    def contexted_clone_votes_to_discard?(questions)
      questions.any? do |question|
        question.poll.test_mode? && question.contexted_clone_votes.exists?
      end
    end
end
