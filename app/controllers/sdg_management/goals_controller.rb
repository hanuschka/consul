class SDGManagement::GoalsController < SDGManagement::BaseController
  load_and_authorize_resource class: "SDG::Goal"

  def index
    @goals = @goals.active.sorted
  end
end
