Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Defines the root path route ("/")
  root to: 'home#index'
  get '/new', to: 'home#new'
  post '/create_challenge', to: 'home#create_challenge'
  post '/accept_challenge', to: 'home#accept_challenge'
  get '/join_match/:match_key', to: 'home#join_match', as: 'join_match'
  resources :books, only: [:index]

  post '/check_input', to: 'game#check_input'

  # Daily puzzles: one per difficulty per day, reset at midnight Eastern.
  get   "/daily",                     to: "daily#index",       as: :daily
  post  "/daily/check_input",         to: "daily#check_input", as: :daily_check_input
  patch "/daily/attempts/:uuid/name", to: "daily#update_name", as: :daily_attempt_name
  constraints difficulty: /easy|medium|hard|very_hard/ do
    get  "/daily/:difficulty",       to: "daily#show",  as: :daily_puzzle
    post "/daily/:difficulty/start", to: "daily#start", as: :start_daily_puzzle
  end

  # Records client-side interactions (e.g. copy-button clicks) as Ahoy events.
  # Path is deliberately terse ("et" = event tracking) so adblockers don't
  # block it on words like "track" or "ahoy" — this is first-party analytics.
  post '/et', to: 'events#create'

  resources :games, only: [:show] do
    post :check_input, as: "check_input"
    # Polled by the waiting screen to catch a start it missed while the tab
    # was in the background (see waiting_controller.js).
    get :status, to: "games#status", as: "status"

    post :create_rematch, to: 'games#create_rematch', as: 'create_rematch'
    post :accept_rematch, to: 'games#accept_rematch', as: 'accept_rematch'
    post :reject_rematch, to: 'games#reject_rematch', as: 'reject_rematch'
  end

  # Hidden admin dashboard (HTTP Basic Auth via ENV). Mounted at /dash to avoid
  # the /admin path that rack-attack blocks. Add new sections by adding
  # controllers/views under dash/.
  namespace :dash do
    root to: "dashboard#index"
    get "daily", to: "daily#index", as: :daily
    resources :daily_puzzles, only: [:index, :show], path: "daily/puzzles"
    resources :daily_attempts, only: [:show], path: "daily/attempts"
    get "versus", to: "versus#index", as: :versus
    resources :matches, only: [:index, :show]
  end
end
