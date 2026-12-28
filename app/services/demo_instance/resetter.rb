# Nightly reset of the demo instance: removes what visitors added since the last build,
# then builds the sample content again with today's dates.
#
# Removed are records created after the baseline whose author is not an administrator (or
# that have no author at all), and the visitor accounts registered since then. Content that
# administrators add in /adm stays, and so does everything that existed before the baseline.
class DemoInstance::Resetter
  # Children before parents, accounts last.
  MODELS = %w[
    Vote Flag Follow
    Poll::Answer Poll::Voter ProjektQuestionAnswer
    Legislation::Answer Legislation::Annotation Legislation::Proposal
    FormularAnswer ProjektEventRegistration DirectMessage ProposalNotification
    Comment ProjektPointOfInterestPin ProjektArgument
    Proposal Debate Idea Budget::Investment DeficiencyReport Offer MunicipalPlan
  ].freeze

  AUTHOR_COLUMNS = %w[author_id user_id voter_id sender_id].freeze

  attr_reader :log, :force

  def self.call(...)
    new(...).call
  end

  def initialize(force: false, log: ->(message) { Rails.logger.info("[DemoInstance] #{message}") })
    @force = force
    @log = log
  end

  def call
    DemoInstance.ensure_instance!(force: force)

    baseline = DemoInstance.baseline_at
    raise DemoInstance::Error,
"No baseline: run demo_instance:seed once before the first reset" if baseline.blank?

    removed = MODELS.filter_map(&:safe_constantize).sum { |model| remove(model, baseline) }
    removed += remove_visitors(baseline)
    refresh_vote_counters
    log.call("Removed #{removed} records created after #{baseline.iso8601}")

    DemoInstance::Seeder.call(force: force, log: log)
    DemoInstance.baseline_at = Time.current
    removed
  end

  private

    def protected_user_ids
      @protected_user_ids ||= Administrator.pluck(:user_id) +
                              User.where(email: DemoInstance::Seeder::STAFF_EMAIL).ids
    end

    def remove(model, baseline)
      return 0 unless model.column_names.include?("created_at")

      scope = model.unscoped.where(model.arel_table[:created_at].gt(baseline))
      column = AUTHOR_COLUMNS.find { |name| model.column_names.include?(name) }
      scope = scope.where.not(column => protected_user_ids) if column

      scope.find_each.count do |record|
        remember_votable(record) if record.is_a?(Vote)
        destroy(record)
      end
    end

    def remove_visitors(baseline)
      User.unscoped.where(User.arel_table[:created_at].gt(baseline))
          .where.not(id: protected_user_ids).find_each.count do |user|
        next false if user.roles.any?

        destroy(user) || erase(user)
      end
    end

    def destroy(record)
      record.respond_to?(:really_destroy!) ? record.really_destroy! : record.destroy!
      true
    rescue StandardError => e
      log.call("#{record.class.name} #{record.id} not removed: #{e.class} #{e.message}")
      false
    end

    def erase(user)
      user.erase("demo reset", destroy_votes: true)
      true
    rescue StandardError => e
      log.call("User #{user.id} not erased: #{e.class} #{e.message}")
      false
    end

    def remember_votable(vote)
      (@votables ||= Set.new) << [vote.votable_type, vote.votable_id]
    end

    def refresh_vote_counters
      Array(@votables).each do |type, id|
        votable = type.safe_constantize&.unscoped&.find_by(id: id)
        votable.update_cached_votes if votable.respond_to?(:update_cached_votes)
      end
    end
end
