module BudgetInvestments
  # Gives several proposals of a budget the same values in its assignment fields. Fields that are not
  # named keep their values.
  class SetFieldValues < ApplicationService
    # The values as { field => value }, with nil to empty a field.
    def initialize(investment_ids, values)
      @investment_ids = investment_ids
      @values = values
    end

    # Returns the number of proposals that changed.
    def call
      ApplicationRecord.transaction do
        @values.flat_map { |field, value| value ? assign(field, value) : clear(field) }.uniq.size
      end
    end

    private

      def assignments(field)
        Budget::FieldAssignment.where(field: field, investment_id: @investment_ids)
      end

      def assign(field, value)
        changed = @investment_ids - assignments(field).where(value: value).pluck(:investment_id)

        if changed.any?
          Budget::FieldAssignment.upsert_all(
            changed.map { |id| { investment_id: id, field_id: field.id, value_id: value.id } },
            unique_by: %i[investment_id field_id]
          )
        end

        changed
      end

      def clear(field)
        changed = assignments(field).pluck(:investment_id)
        assignments(field).delete_all

        changed
      end
  end
end
