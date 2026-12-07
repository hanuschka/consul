class Adm::Projekts::ProjektImportPromptPolicy < ApplicationPolicy
  # Saved prompts are one library shared by everyone who may start an import:
  # whoever can use a prompt can also change or delete it.
  class Scope < Scope
    def resolve
      if Adm::Projekts::ProjektPolicy.new(user, ::Projekt).create?
        scope.all
      else
        scope.none
      end
    end
  end
end
