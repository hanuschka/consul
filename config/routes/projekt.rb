resources :projekts, only: [:index, :show] do
  resources :projekt_questions, only: [:index, :show]
  resources :projekt_question_answers, only: [:create, :update]
  resource :subscription, only: [:update], controller: "projekt_subscriptions"

  collection do
    get :footer_comments
  end

  member do
    get :json_data
    get :map_html
  end
end

get :events, to: "projekt_events#index", as: :projekt_events
get "events/:id", to: "projekt_events#show", as: :projekt_event

resources :projekt_events, only: [] do
  resources :projekt_event_registrations, only: [:create, :destroy]
end

get "projekt_event_registrations/confirm/:token",
    to: "projekt_event_registrations#confirm",
    as: :confirm_projekt_event_registration

resources :projekt_livestreams, only: [:show] do
  member do
    post :new_questions
  end
end

resources :projekt_phases, only: [] do
  member do
    get :map_html
    post :mitmachbox_response, to: "mitmachbox_responses#create"
    get :mitmachbox_tafel_image, to: "mitmachbox_scenes#tafel_image"
    post :marked_areas_check, to: "marked_areas_checks#create"
    post :create_stat_question
    get :stat_question_status
    get :download_stat_answer
    delete :delete_stat_question
    get :download_all_stat_answers
    get :download_clustering
  end

  resource :own_contributions, only: [:show], controller: "evaluation_own_contributions"
end
