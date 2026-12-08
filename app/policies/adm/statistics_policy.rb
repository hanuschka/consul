class Adm::StatisticsPolicy < ApplicationPolicy
  def show?
    @user&.administrator?
  end
end
