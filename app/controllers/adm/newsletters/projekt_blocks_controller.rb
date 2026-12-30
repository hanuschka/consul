class Adm::Newsletters::ProjektBlocksController < Adm::BaseController
  def show
    authorize [:adm, :newsletters, :projekt_block]
    projekt = Projekt.visible_for(nil).find(params[:id])

    render ::Newsletters::ProjektBlockComponent.new(projekt: projekt), layout: false
  end
end
