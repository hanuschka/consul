class Adm::Offers::CategoriesController < Adm::Offers::BaseController
  before_action :set_group, only: [:index, :new, :create, :order_categories]
  before_action :set_category, only: [:edit, :update, :destroy]

  def index
    authorize Offer::Category, :index?, policy_class: Adm::Offers::CategoryPolicy

    @groups = Offer::CategoryGroup.includes(:translations)
    @categories = policy_scope(Offer::Category, policy_scope_class: Adm::Offers::CategoryPolicy::Scope)
                    .where(group: @group)
    @breadcrumbs = [{ name: t("adm.offers.category_groups.index.title"),
                      url: adm_offers_category_groups_path, icon: "category" },
                    { name: @group.name }]
  end

  def new
    @category = Offer::Category.new(group: @group)
    authorize @category, policy_class: Adm::Offers::CategoryPolicy

    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    @category = Offer::Category.new(category_params.merge(group: @group))
    authorize @category, policy_class: Adm::Offers::CategoryPolicy

    if @category.save
      redirect_to adm_offers_categories_path(group_id: @group.id), notice: t(".success")
    else
      @breadcrumbs = breadcrumbs_for_action(t("adm.offers.categories.new.title"))
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    if @category.update(category_params)
      redirect_to adm_offers_categories_path(group_id: @group.id), notice: t(".success")
    else
      @breadcrumbs = breadcrumbs_for_action(t("adm.offers.categories.edit.title"))
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @category.destroy
      redirect_to adm_offers_categories_path(group_id: @group.id), notice: t(".success")
    else
      redirect_to adm_offers_categories_path(group_id: @group.id), alert: t(".cannot_destroy")
    end
  end

  def order_categories
    authorize Offer::Category, :update?, policy_class: Adm::Offers::CategoryPolicy

    @group.categories.order_categories(params[:tree].map { |item| item[:id] })
    head :ok
  end

  private

    def set_group
      @group = params[:group_id].present? ? Offer::CategoryGroup.find(params[:group_id]) : Offer::CategoryGroup.first!
    end

    def set_category
      @category = Offer::Category.find(params[:id])
      @group = @category.group
      authorize @category, policy_class: Adm::Offers::CategoryPolicy
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: t("adm.offers.category_groups.index.title"),
          url: adm_offers_category_groups_path, icon: "category" },
        { name: @group.name, url: adm_offers_categories_path(group_id: @group.id) },
        { name: action_title }
      ]
    end

    def category_params
      params.require(:offer_category).permit(:name, :keywords)
    end
end
