class Adm::Projekts::Imports::PromptsController < Adm::Projekts::BaseController
  before_action :authorize_create
  before_action :find_prompt, only: [:show, :edit, :update, :destroy]

  def index
    @pagy, @prompts = pagy(visible_prompts.ordered.includes(user: :organization))
    @guidelines_editable = Adm::Projekts::ProjektImportGuidelinesPolicy
      .new(current_user, :projekt_import_guidelines)
      .update?
    @guidelines = Setting[::ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY]
    @evaluation_context_included = ::ProjektImports::PlatformGuidelines.evaluation_context_included?
    @evaluation_context_present = Setting[::Ai::EvaluationContext::SETTING_KEY].present?
    @breadcrumbs = breadcrumbs
  end

  # The pickers list names only and fetch the text of the prompt picked, so an
  # import page does not carry the text of every saved prompt.
  def show
    respond_to do |format|
      format.html { redirect_to edit_adm_projekts_imports_prompt_path(@prompt) }
      format.json { render json: prompt_payload }
    end
  end

  def new
    @prompt = ::ProjektImportPrompt.new
    @breadcrumbs = breadcrumbs(t("adm.projekts.imports.prompts.new.title"))
  end

  def create
    @prompt = ::ProjektImportPrompt.new(prompt_params.merge(user: current_user))

    respond_to do |format|
      if save_prompt
        format.html do
          redirect_to(
            adm_projekts_imports_prompts_path,
            notice: t("adm.projekts.imports.prompts.create.success")
          )
        end
        format.json { render json: prompt_payload, status: :created }
      else
        format.html { render_form(:new) }
        format.json do
          render json: { errors: @prompt.errors.full_messages }, status: :unprocessable_entity
        end
      end
    end
  end

  def edit
    @breadcrumbs = breadcrumbs(t("adm.projekts.imports.prompts.edit.title"))
  end

  def update
    @prompt.assign_attributes(prompt_params)

    if save_prompt
      redirect_to(
        adm_projekts_imports_prompts_path,
        notice: t("adm.projekts.imports.prompts.update.success")
      )
    else
      render_form(:edit)
    end
  end

  # The text was copied into each import that used it, so removing the prompt
  # leaves those imports and their chats exactly as they were.
  def destroy
    @prompt.destroy!

    redirect_to(
      adm_projekts_imports_prompts_path,
      notice: t("adm.projekts.imports.prompts.destroy.success")
    )
  end

  private

    def authorize_create
      authorize [:adm, :projekts, ::Projekt], :create?
    end

    def visible_prompts
      policy_scope(
        ::ProjektImportPrompt,
        policy_scope_class: Adm::Projekts::ProjektImportPromptPolicy::Scope
      )
    end

    def find_prompt
      @prompt = visible_prompts.find(params[:id])
    end

    def prompt_params
      params.require(:projekt_import_prompt).permit(:name, :body)
    end

    # Two people saving the same name at once both pass the validation; the
    # unique index stops the second, which then reads like any taken name.
    def save_prompt
      @prompt.save
    rescue ActiveRecord::RecordNotUnique
      @prompt.errors.add(:name, :taken)
      false
    end

    def prompt_payload
      {
        id: @prompt.id,
        name: @prompt.name,
        body: @prompt.body,
        url: adm_projekts_imports_prompt_path(@prompt, format: :json)
      }
    end

    def render_form(action)
      @breadcrumbs = breadcrumbs(t("adm.projekts.imports.prompts.#{action}.title"))

      render action, status: :unprocessable_entity
    end

    def breadcrumbs(current_title = nil)
      items = [
        { name: t("adm.projekts.home.title"), url: adm_projekts_root_path },
        { name: t("adm.projekts.imports.index.title"), url: adm_projekts_imports_path }
      ]

      if current_title.blank?
        return items + [{ name: t("adm.projekts.imports.prompts.index.title") }]
      end

      items + [
        { name: t("adm.projekts.imports.prompts.index.title"), url: adm_projekts_imports_prompts_path },
        { name: current_title }
      ]
    end
end
