# The instance page /adm/mitmachbox: boxes, loans and the Dauertafel belong to
# the whole instance, so only administrators see and change them.
class Adm::MitmachboxInstancePolicy < ApplicationPolicy
  def show?
    @user&.administrator?
  end

  def update?
    @user&.administrator?
  end
end
