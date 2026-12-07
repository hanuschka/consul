class Adm::Projekts::ProjektImportGuidelinesPolicy < ApplicationPolicy
  # The guidelines steer every import on the instance, so changing them is an
  # administrator's call; projekt managers read them on the same page.
  def update?
    @user&.administrator?
  end
end
