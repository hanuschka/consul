namespace :adm do
  scope :offers, module: :offers, as: :offers do
    root to: "home#show"
    get "list", to: "offers#index", as: :offers_list

    resources :category_groups, except: :show do
      patch :order_category_groups, on: :collection
    end

    resources :categories, except: :show do
      patch :order_categories, on: :collection
    end

    resources :providers, except: :show

    resource :settings, only: :show, controller: "settings" do
      get :dashboard, on: :member
      get :contact_persons, on: :member
    end

    resources :contact_persons, controller: "/adm/section_contact_people",
              only: [:new, :create, :edit, :update, :destroy],
              path: "settings/contact_persons",
              defaults: { adm_section: "offers" } do
      post :search, on: :collection
    end

    resources :managers, only: [:index, :new, :destroy] do
      post :search, on: :collection
    end

    resource :import, only: [:new, :create], controller: "imports" do
      get :template
      get :sample
    end

    resources :offers, only: [:edit, :update, :destroy], path: "" do
      member do
        patch :mark_checked
        patch :suspend
        patch :unsuspend
      end
    end
  end
end
