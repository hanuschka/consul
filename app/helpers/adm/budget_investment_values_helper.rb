module Adm::BudgetInvestmentValuesHelper
  # What the list of proposals shows in a column that can be changed there. The column is an attribute
  # or an assignment field of the budget.
  def budget_investment_value(investment, column)
    case column
    when Budget::AssignmentField then investment.assigned_value(column)&.name
    when :feasibility then Budget::Investment.human_attribute_name("feasibility_#{investment.feasibility}")
    when :price then investment.formatted_price
    else human_boolean(investment.public_send(column))
    end
  end

  def budget_investment_value_id(investment, column)
    name = column.is_a?(Budget::AssignmentField) ? "assignment_field_#{column.id}" : column

    dom_id(investment, "#{name}_value")
  end
end
