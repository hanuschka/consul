class Adm::Offers::CategoryGroupsController < Adm::Offers::BaseController
  before_action :set_group, only: [:edit, :update, :destroy]

  def index
    authorize Offer::CategoryGroup, :index?, policy_class: Adm::Offers::CategoryPolicy

    @groups = policy_scope(Offer::CategoryGroup, policy_scope_class: Adm::Offers::CategoryPolicy::Scope)
                .includes(:translations)
    @value_counts = Offer::Category.unscoped.group(:offer_category_group_id).count
    @breadcrumbs = [{ name: t("adm.offers.category_groups.index.title"), icon: "category" }]
  end

  def new
    @group = Offer::CategoryGroup.new
    authorize @group, policy_class: Adm::Offers::CategoryPolicy

    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    @group = Offer::CategoryGroup.new(group_params.merge(given_order: next_position))
    authorize @group, policy_class: Adm::Offers::CategoryPolicy

    if @group.save
      redirect_to adm_offers_category_groups_path, notice: t(".success")
    else
      @breadcrumbs = breadcrumbs_for_action(t("adm.offers.category_groups.new.title"))
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    if @group.update(group_params)
      redirect_to adm_offers_category_groups_path, notice: t(".success")
    else
      @breadcrumbs = breadcrumbs_for_action(t("adm.offers.category_groups.edit.title"))
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @group.destroy
      redirect_to adm_offers_category_groups_path, notice: t(".success")
    else
      redirect_to adm_offers_category_groups_path, alert: @group.errors.full_messages.to_sentence
    end
  end

  def order_category_groups
    authorize Offer::CategoryGroup, :update?, policy_class: Adm::Offers::CategoryPolicy

    Offer::CategoryGroup.order_groups(params[:tree].map { |item| item[:id] })
    head :ok
  end

  private

    def set_group
      @group = Offer::CategoryGroup.find(params[:id])
      authorize @group, policy_class: Adm::Offers::CategoryPolicy
    end

    def next_position
      Offer::CategoryGroup.unscoped.maximum(:given_order).to_i + 1
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: t("adm.offers.category_groups.index.title"),
          url: adm_offers_category_groups_path, icon: "category" },
        { name: action_title }
      ]
    end

    def group_params
      params.require(:offer_category_group).permit(:name, :required)
    end
end
