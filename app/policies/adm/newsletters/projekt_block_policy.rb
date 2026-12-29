class Adm::Newsletters::ProjektBlockPolicy < ApplicationPolicy
  def show?
    @user&.administrator?
  end
end
