load Rails.root.join("app", "models", "concerns", "relationable.rb")

module Relationable
  alias_method :consul_relationed_contents, :relationed_contents

  # A list leaves a proposal waiting for admin acceptance out for everybody,
  # its author and staff included: they find it on its own page.
  def relationed_contents
    consul_relationed_contents.reject do |related|
      related.is_a?(Proposal) && !related.admin_accepted?
    end
  end
end
