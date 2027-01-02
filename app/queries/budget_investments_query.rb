class BudgetInvestmentsQuery < ApplicationQuery
  SEARCHABLE_FIELDS = %i[title].freeze
  SORTABLE_FIELDS = %i[total_votes flags_count].freeze
  FILTERABLE_FIELDS = %i[feasibility valuation_finished preselected selected winner].freeze
  MODERATION_STATUSES = %w[flagged ignored hidden].freeze
  ASSIGNMENT_FIELD_PARAM = /\Aassignment_field_(\d+)\z/
  REVIEWER_PARAM = /\A(valuator|group)_(\d+)\z/
  WITHOUT_VALUE = "none".freeze

  def initialize(base_scope, params = {})
    @base_scope = base_scope
    @params = params
  end

  def call
    base_scope
      .then { |scope| apply_search(scope) }
      .then { |scope| apply_filters(scope) }
      .then { |scope| apply_moderation_filter(scope) }
      .then { |scope| apply_assignment_filters(scope) }
      .then { |scope| apply_reviewer_filter(scope) }
      .then { |scope| apply_sorting(scope) }
  end

  private

    attr_reader :base_scope, :params

    def searchable_fields
      SEARCHABLE_FIELDS
    end

    def sortable_fields
      SORTABLE_FIELDS
    end

    def filterable_fields
      FILTERABLE_FIELDS
    end

    def apply_sorting(scope)
      assignment_field_id = params[:sort_by].to_s[ASSIGNMENT_FIELD_PARAM, 1]
      return sort_by_assignment(scope, assignment_field_id) if assignment_field_id

      field = params[:sort_by]&.to_sym
      return scope unless sortable_fields.include?(field)

      if scope.klass.respond_to?(:"sort_by_#{field}")
        scope.send(:"sort_by_#{field}")
      else
        direction = params[:sort_direction]&.downcase
        direction = %w[asc desc].include?(direction) ? direction : "asc"
        scope.order(field => direction)
      end
    end

    def apply_filters(scope)
      scope = super(scope)

      district_ids = Array(params[:district]).reject(&:blank?)
      if district_ids.present?
        scope = scope.joins(:map_location).where(map_locations: { registered_address_district_id: district_ids })
      end

      scope
    end

    def apply_moderation_filter(scope)
      statuses = Array(params[:moderation_status]).select { |s| MODERATION_STATUSES.include?(s) }
      return scope if statuses.blank?

      table = Budget::Investment.arel_table
      conditions = statuses.map { |s| moderation_condition(table, s) }
      scope.where(conditions.reduce(:or))
    end

    def apply_assignment_filters(scope)
      params.keys.grep(ASSIGNMENT_FIELD_PARAM).reduce(scope) do |filtered, key|
        values = Array(params[key]).map(&:to_s).compact_blank
        next filtered if values.empty?

        assigned = Budget::FieldAssignment.where(field_id: key.to_s[ASSIGNMENT_FIELD_PARAM, 1])
        matching = filtered.where(id: assigned.where(value_id: values - [WITHOUT_VALUE])
                                              .select(:investment_id))
        next matching unless values.include?(WITHOUT_VALUE)

        matching.or(filtered.where.not(id: assigned.select(:investment_id)))
      end
    end

    # A reviewer is found by the assignment to the person and by the one to their group.
    def apply_reviewer_filter(scope)
      values = Array(params[:valuator]).map(&:to_s).compact_blank
      return scope if values.empty?

      chosen = values.filter_map { |value| value.match(REVIEWER_PARAM)&.captures }.group_by(&:first)
                     .transform_values { |pairs| pairs.map(&:last) }
      valuator_ids = chosen.fetch("valuator", [])
      group_ids = chosen.fetch("group", []) +
                  Valuator.where(id: valuator_ids).where.not(valuator_group_id: nil).pluck(:valuator_group_id)

      matching = scope.where(id: reviewed_ids(Budget::ValuatorAssignment, valuator_id: valuator_ids))
                      .or(scope.where(id: reviewed_ids(Budget::ValuatorGroupAssignment,
                                                       valuator_group_id: group_ids)))
      return matching unless values.include?(WITHOUT_VALUE)

      matching.or(scope.where.not(id: reviewed_ids(Budget::ValuatorAssignment))
                       .where.not(id: reviewed_ids(Budget::ValuatorGroupAssignment)))
    end

    def reviewed_ids(assignments, conditions = {})
      assignments.where(conditions).where.not(investment_id: nil).select(:investment_id)
    end

    # Investments without a value come last in both directions.
    def sort_by_assignment(scope, field_id)
      value_name = Budget::FieldAssignment
        .joins(:value)
        .where(field_id: field_id)
        .where("budget_field_assignments.investment_id = budget_investments.id")
        .select("LOWER(budget_assignment_values.name)")
      direction = params[:sort_direction].to_s.casecmp?("desc") ? "DESC" : "ASC"

      scope.reorder(Arel.sql("(#{value_name.to_sql}) #{direction} NULLS LAST"), id: :desc)
    end

    def moderation_condition(table, status)
      case status
      when "flagged"
        table[:flags_count].gt(0)
          .and(table[:ignored_flag_at].eq(nil))
          .and(table[:hidden_at].eq(nil))
      when "ignored"
        table[:ignored_flag_at].not_eq(nil)
          .and(table[:hidden_at].eq(nil))
      when "hidden"
        table[:hidden_at].not_eq(nil)
      end
    end

    def apply_search(scope)
      search_term = searchable_params[:title]
      return scope if search_term.blank?

      scope.left_joins(:translations)
        .where("budget_investment_translations.locale = ?", I18n.locale)
        .where("budget_investment_translations.title ILIKE ?", "%#{escape_like(search_term)}%")
    end
end
