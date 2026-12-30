# A contribution whose text can be evaluated for statements. Deleting it takes
# what was found in it along; hiding it leaves the rows, which then count
# nowhere because the contribution is no longer part of the phase's selection.
module EvaluationSourceable
  extend ActiveSupport::Concern

  included do
    has_many :evaluation_sources, as: :source, dependent: :destroy
  end
end
