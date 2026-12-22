Rails.application.routes.draw do
  # Univercart Connect — partner integration (cobrança recorrente externa).
  # Webhook precisa ficar acima do mount Devise pra não passar pelo CSRF/auth chain.
  post 'univercart-webhook', to: 'webhooks/univercart#create'
  namespace :connect do
    get  'setup', to: 'setup#show'
    post 'setup', to: 'setup#create'
    get  'bridge', to: 'bridge#show' # belezaki → univerzap SSO bridge
  end

  # AUTH STARTS
  mount_devise_token_auth_for 'User', at: 'auth', controllers: {
    confirmations: 'devise_overrides/confirmations',
    passwords: 'devise_overrides/passwords',
    sessions: 'devise_overrides/sessions',
    token_validations: 'devise_overrides/token_validations',
    omniauth_callbacks: 'devise_overrides/omniauth_callbacks'
  }, via: [:get, :post]

  post 'resend_confirmation', to: 'auth/resend_confirmations#create'

  ## renders the frontend paths only if its not an api only server
  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('CW_API_ONLY_SERVER', false))
    root to: 'api#index'
  else
    # Domínio de marketing (univerzap.cloud e www) serve a landing; o app continua em app.*
    get '/', to: 'landing#lpteste', constraints: { host: /\A(www\.)?univerzap\.cloud\z/i }

    root to: 'dashboard#index'

    get '/app', to: 'dashboard#index'
    get '/app/*params', to: 'dashboard#index'
    get '/app/accounts/:account_id/settings/inboxes/new/twitter', to: 'dashboard#index', as: 'app_new_twitter_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/microsoft', to: 'dashboard#index', as: 'app_new_microsoft_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/instagram', to: 'dashboard#index', as: 'app_new_instagram_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/tiktok', to: 'dashboard#index', as: 'app_new_tiktok_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_twitter_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_email_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_instagram_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_tiktok_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_instagram_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_tiktok_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_email_inbox_settings'

    resource :widget, only: [:show]
    namespace :survey do
      resources :responses, only: [:show]
    end
    resource :slack_uploads, only: [:show]
  end

  get '/health', to: 'health#show'
  # Dedicated Sidekiq readiness probe for external uptime monitors.
  # 200 = workers alive + queue under 60s latency; 503 otherwise.
  get '/health/sidekiq', to: 'health#sidekiq'
  # Public status page (HTML for humans + JSON for monitors).
  get '/status', to: 'status#show', as: :status_page

  # LGPD public surfaces — versioned via Legal::Versions, no auth.
  get '/termos', to: 'legal#terms'
  get '/privacidade', to: 'legal#privacy'
  get '/terms', to: 'legal#terms'
  get '/privacy', to: 'legal#privacy'

  # Public product documentation — versioned, no auth, self-contained page.
  get '/docs', to: 'docs#show'

  # Public marketing landing page — no auth, self-contained page.
  get '/lp', to: 'landing#show'
  get '/lpteste', to: 'landing#lpteste'
  get '/api', to: 'api#index'
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      # ----------------------------------
      # start of account scoped api routes
      resources :accounts, only: [:create, :show, :update] do
        member do
          post :update_active_at
          get :cache_keys
        end

        scope module: :accounts do
          namespace :actions do
            resource :contact_merge, only: [:create]
          end
          resource :bulk_actions, only: [:create]
          resource :workspace, only: [:show, :update, :destroy]
          resources :agents, only: [:index, :create, :update, :destroy] do
            post :bulk_create, on: :collection
          end
          # `resource :onboarding_state` maps to OnboardingStatesController by Rails
          # convention, but the controller file uses the singular form
          # (OnboardingStateController). Pin the controller explicitly so requests
          # don't blow up with `uninitialized constant Api::V1::Accounts::OnboardingStatesController`.
          resource :onboarding_state, only: [:show, :update], controller: 'onboarding_state'
          namespace :captain do
            resource :preferences, only: [:show, :update]
            resources :assistants do
              member do
                post :playground
              end
              collection do
                get :tools
              end
              resources :inboxes, only: [:index, :create, :destroy], param: :inbox_id
              resources :scenarios
            end
            resources :assistant_responses
            resources :bulk_actions, only: [:create]
            resources :copilot_threads, only: [:index, :create] do
              resources :copilot_messages, only: [:index, :create]
            end
            resources :custom_tools do
              post :test, on: :collection
            end
            resources :documents, only: [:index, :show, :create, :destroy] do
              post :sync, on: :member
            end
            resource :tasks, only: [], controller: 'tasks' do
              post :rewrite
              post :summarize
              post :reply_suggestion
              post :label_suggestion
              post :follow_up
            end
          end
          resource :saml_settings, only: [:show, :create, :update, :destroy]
          resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
            delete :avatar, on: :member
            post :reset_access_token, on: :member
            post :reset_secret, on: :member
          end
          resources :contact_inboxes, only: [] do
            collection do
              post :filter
            end
          end
          resources :assignable_agents, only: [:index]
          resource :audit_logs, only: [:show]
          resources :callbacks, only: [] do
            collection do
              post :register_facebook_page
              get :register_facebook_page
              post :facebook_pages
              post :reauthorize_page
            end
          end
          resources :canned_responses, only: [:index, :create, :update, :destroy]
          resources :automation_rules, only: [:index, :create, :show, :update, :destroy] do
            post :clone
          end
          resources :macros, only: [:index, :create, :show, :update, :destroy] do
            post :execute, on: :member
          end
          resources :sla_policies, only: [:index, :create, :show, :update, :destroy]
          resources :custom_roles, only: [:index, :create, :show, :update, :destroy]
          resources :agent_capacity_policies, only: [:index, :create, :show, :update, :destroy] do
            scope module: :agent_capacity_policies do
              resources :users, only: [:index, :create, :destroy]
              resources :inbox_limits, only: [:create, :update, :destroy]
            end
          end
          resources :campaigns, only: [:index, :create, :show, :update, :destroy]
          resources :dashboard_apps, only: [:index, :show, :create, :update, :destroy]
          namespace :channels do
            resource :twilio_channel, only: [:create]
          end
          resources :conversations, only: [:index, :create, :show, :update, :destroy] do
            collection do
              get :meta
              get :search
              get :created_per_day
              post :filter
            end
            scope module: :conversations do
              resources :messages, only: [:index, :create, :destroy, :update] do
                member do
                  post :translate
                  post :retry
                  post :react
                end
              end
              resources :assignments, only: [:create]
              resources :labels, only: [:create, :index]
              resource :participants, only: [:show, :create, :update, :destroy]
              resource :direct_uploads, only: [:create]
              resource :draft_messages, only: [:show, :update, :destroy]
              resources :kanban_tasks, only: [:index]
              resource :chatflow_state, only: [:show], controller: 'chatflow_state' do
                post :pause
                post :resume
              end
            end
            member do
              post :mute
              post :unmute
              post :transcript
              post :toggle_status
              post :toggle_priority
              post :toggle_pin
              post :toggle_typing_status
              post :update_last_seen
              post :unread
              post :custom_attributes
              post :schedule
              post :attach_to_kanban
              post :autopilot
              get :attachments
              get :inbox_assistant
              get :reporting_events if ChatwootApp.enterprise?
            end
          end

          resources :search, only: [:index] do
            collection do
              get :conversations
              get :messages
              get :contacts
              get :articles
            end
          end

          resources :companies, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :search
            end
            member do
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :companies do
              resources :contacts, only: [:index, :create, :destroy] do
                collection do
                  get :search
                end
              end
            end
          end
          resources :contacts, only: [:index, :show, :update, :create, :destroy] do
            collection do
              get :active
              get :stats
              get :search
              post :filter
              post :import
              post :export
            end
            member do
              get :contactable_inboxes
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :contacts do
              resources :conversations, only: [:index]
              resources :contact_inboxes, only: [:create]
              resources :labels, only: [:create, :index]
              resources :notes
              post :call, on: :member, to: 'calls#create' if ChatwootApp.enterprise?
            end
          end
          resources :csat_survey_responses, only: [:index] do
            collection do
              get :metrics
              get :download
            end
            member do
              patch :update if ChatwootApp.enterprise?
            end
          end
          resources :applied_slas, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :reporting_events, only: [:index] if ChatwootApp.enterprise?
          resources :custom_attribute_definitions, only: [:index, :show, :create, :update, :destroy]
          resources :custom_filters, only: [:index, :show, :create, :update, :destroy]
          resources :inboxes, only: [:index, :show, :create, :update, :destroy] do
            get :assignable_agents, on: :member
            get :campaigns, on: :member
            get :agent_bot, on: :member
            post :set_agent_bot, on: :member
            delete :avatar, on: :member
            post :sync_templates, on: :member
            # Criar e acompanhar template sem sair do produto. Aninhado na caixa
            # porque template pertence ao WABA daquela caixa, não à conta.
            resources :whatsapp_templates, only: [:index, :create, :destroy], param: :id
            get :health, on: :member
            post :register_webhook, on: :member
            post :reset_secret, on: :member
            if ChatwootApp.enterprise?
              resource :conference, only: %i[create destroy], controller: 'conference' do
                get :token, on: :member
              end
            end

            resource :csat_template, only: [:show, :create], controller: 'inbox_csat_templates' do
              post :analyze, on: :collection
            end
          end

          resources :inbox_members, only: [:create, :show], param: :inbox_id do
            collection do
              delete :destroy
              patch :update
            end
          end
          resources :labels, only: [:index, :show, :create, :update, :destroy]
          resources :team_contacts, only: [:index, :create, :destroy]
          resources :ad_names, only: [:update]
          resources :vertical_statuses, only: [:index] do
            collection do
              get :catalog
              patch :selection
            end
          end
          resources :inbox_groups, only: [:index, :create, :update, :destroy]

          resources :funnels do
            resources :funnel_stages, only: [:index, :show, :create, :update, :destroy] do
              collection do
                post :reorder
              end
            end
            resources :funnel_custom_fields, only: [:index, :show, :create, :update, :destroy] do
              collection do
                post :reorder
              end
            end
            resources :kanban_tasks, only: [:index, :create] do
              collection do
                get :export
              end
            end
          end

          resources :kanban_tasks, only: [:show, :update, :destroy] do
            member do
              post :move
              post :attach_conversation
              delete :detach_conversation
            end
            resources :kanban_task_activities, only: [:index], path: 'activities'
            resources :kanban_task_time_entries, only: [:index], path: 'time_entries' do
              collection do
                post :start
                post :stop
              end
            end
          end

          # Configurable kanban automations — event-driven rule engine
          # that fires on KanbanTask lifecycle events (created, moved,
          # assigned, completed, overdue, etc.) and runs an ordered
          # action chain (send message, move card, webhook, ...).
          resources :kanban_automations, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :test
              post :run
            end
          end

          # Tasks module (T1) — personal/team task list separate from the
          # kanban board. Each task ships with assignees, rich-text
          # description + comments, and an activity log surfaced via the
          # `:activities` member route.
          resources :tasks do
            collection do
              post :bulk
              get  :team_workload
              get  :reports
            end
            member do
              post :assign
              delete 'assignees/:user_id', action: :unassign
              post :complete
              post :comments, action: :add_comment
              get :activities
              post :convert_to_kanban_card
            end
          end

          # T4: saved filter presets for the Tasks list (per-user or
          # shared/team views).
          resources :task_views, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :set_default
            end
          end

          # Internal team chat — Slack/Discord-style channels + messages
          # scoped to the account. Real-time delivery via
          # AccountTeamChatChannel; this REST surface backs load + CRUD.
          resources :team_chat_channels, only: [:index, :show, :create, :update, :destroy] do
            resources :team_chat_messages, only: [:index, :create, :update, :destroy],
                                           path: 'messages'
          end

          # Chatflow — visual chatbot flow builder. A `chatflow` owns a graph
          # of `nodes` (etapas: send message/audio/media, SAC menu, set
          # label, end) wired by `edges`. The engine runs flows against live
          # conversations; bot messages are created through MessageBuilder so
          # they render inside Chatwoot AND dispatch to WhatsApp via WAHA.
          resources :chatflows do
            collection do
              get :templates
              post :from_template
              get :options
            end
            member do
              post :activate
              post :archive
              post :test
              post :stop_test
              post :run
              get :funnel
              post :simulate
            end
            resources :chatflow_nodes, only: [:create, :update, :destroy], path: 'nodes'
            resources :chatflow_edges, only: [:create, :destroy], path: 'edges'
          end

          # Broadcast — mass WhatsApp dispatch. A `broadcast` resolves an
          # audience (labels, kanban stages, manual ids, phone lists) and
          # dispatches an outgoing message per recipient through MessageBuilder
          # (WAHA send mode) using an adaptive, human-like throttle.
          resources :broadcasts do
            member do
              post :launch
              post :pause
              post :retry_failed
              get :audience_preview
              get :recipients
              get :export
              post :duplicate
            end
            collection do
              get :templates
              get :stats
              post :variations
            end
          end
          # Listas de distribuição (fotos de contatos para disparo): de grupo
          # do WhatsApp (extração pela WAHA), CSV, manual ou filtro.
          resources :contact_lists, only: [:index, :show, :create, :update, :destroy] do
            member do
              get :members
              post :add_members
              post :remove_members
              post :import_csv
              post :refresh
              post :deduplicate
              get :export
            end
            collection do
              get :stats
              get :groups
              post :merge
              post :extract_group
            end
          end
          # Mensagens agendadas para uma conversa (composer e ficha da cliente)
          # e as sequências presas ao horário agendado (lembrete / pós).
          resources :scheduled_messages, only: [:index, :create, :update, :destroy] do
            collection do
              get :best_time
            end
          end
          resources :message_sequences, only: [:index, :create, :update, :destroy]
          # Formulários nativos do WhatsApp (Flows). Na conta, e não na caixa,
          # porque o builder do Chatflow lista todos; cada Flow sabe a caixa
          # (WABA) a que pertence.
          resources :whatsapp_flows, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :publish
              post :deprecate
              post :sync
            end
            get :templates, on: :collection
          end

          # Media for chatflow nodes is authored before any conversation
          # exists, so it uploads against the account (not a conversation).
          resource :chatflow_direct_uploads, only: [:create], controller: 'chatflows/direct_uploads'

          # Metas — sales goals (admin sets per-agent targets) and sale_records
          # (agents register sale values against a contact). Progress is derived
          # live from the records within each goal's current window.
          resources :sales_goals, only: [:index, :create, :update, :destroy]
          resources :sale_records, only: [:index, :create]

          # Personal-access-style tokens for the public Kanban API
          # (`/api/v2/kanban/*`). Raw value returned ONCE on create —
          # store SHA-256 digest only. Admin-only.
          resources :kanban_api_tokens, only: [:index, :show, :create, :destroy] do
            member do
              post :revoke
            end
          end

          # Outbound webhook subscriptions for the public API. Each
          # subscription gets a per-row HMAC secret used to sign every
          # delivery (HTTPSig-style verification on the receiver).
          resources :kanban_webhook_subscriptions, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :test
            end
          end

          resources :notifications, only: [:index, :update, :destroy] do
            collection do
              post :read_all
              get :unread_count
              post :destroy_all
            end
            member do
              post :snooze
              post :unread
            end
          end
          resource :notification_settings, only: [:show, :update]

          resources :teams do
            resources :team_members, only: [:index, :create] do
              collection do
                delete :destroy
                patch :update
              end
            end
          end

          # Assignment V2 Routes
          resources :assignment_policies do
            resources :inboxes, only: [:index, :create, :destroy], module: :assignment_policies
          end

          resources :inboxes, only: [] do
            resource :assignment_policy, only: [:show, :create, :destroy], module: :inboxes
          end

          namespace :twitter do
            resource :authorization, only: [:create]
          end

          namespace :microsoft do
            resource :authorization, only: [:create]
          end

          namespace :google do
            resource :authorization, only: [:create]
          end

          namespace :instagram do
            resource :authorization, only: [:create]
          end

          namespace :tiktok do
            resource :authorization, only: [:create]
          end

          namespace :notion do
            resource :authorization, only: [:create]
          end

          namespace :ai do
            # Every agent of the account at once, for the Relatórios screen.
            # The per-agent `analytics` action below answers for one agent and
            # cannot answer the question an account with several of them has:
            # which one is worth the money.
            resource :report, only: [:show], controller: 'reports'
            # O Guia: o agente que responde dúvidas sobre o próprio produto. Fica
            # fora de `assistants` de propósito — ninguém edita o prompt dele — e
            # nasce na primeira vez que alguém abre a ajuda.
            resource :wiki, only: [:show], controller: 'wiki'
            # Ready-made agents per vertical: the answer to the blank system
            # prompt that stops a new operator from ever finishing setup.
            resources :assistant_templates, only: [:index, :show]
            resources :assistants do
              member do
                post :duplicate
                # Measured performance for this agent (volume, cost, latency,
                # reliability) plus the last replies it actually sent.
                get :analytics
                # What customers keep asking, straight from the response log.
                get :themes
              end
              resources :trainings, only: [:index, :create, :update, :destroy]
              resources :intents, only: [:index, :create, :update, :destroy]
              # The workspace's own HTTP integrations this agent can call (univercart etc.).
              resources :custom_tools, only: [:index, :create, :update, :destroy]
              # The agent's own Google Calendar grant. Per agent, so one
              # operator can run a salon and a clinic without their agendas
              # ever seeing each other.
              resource :calendar_connection, only: [:show, :create, :destroy], controller: 'calendar_connections'
              # The other agenda: a salon already running on belezaki keeps its
              # services, professionals and hours there. One agenda per agent —
              # connecting this one requires the Google grant to be gone.
              resource :belezaki_connection, only: [:show, :create, :destroy], controller: 'belezaki_connections'
              # "Configurar negócio": the agenda's name, the week and the rules,
              # read and written as one form so the operator cannot leave the
              # screen half-applied.
              resource :calendar_setup, only: [:show, :update], controller: 'calendar_setup'
              # A list that grows over months, unlike the form above.
              resources :calendar_services, only: [:index, :create, :update, :destroy]
              # Test sandbox: talk to this assistant as if you were a customer.
              resource :playground, only: [:show, :create, :destroy], controller: 'playground'
              # Supervision queue: every reply the agent produced, the automatic
              # review flags on it, and the human verdict.
              resources :responses, only: [:index] do
                member do
                  post :feedback, to: 'response_feedbacks#create'
                  post :apply_feedback, to: 'response_feedbacks#apply'
                end
              end
              # Versioned instructions plus the A/B lab that decides whether a
              # candidate is allowed to answer real customers.
              resources :prompt_versions, only: [:index, :show, :create] do
                collection do
                  post :rollback
                end
                member do
                  post :promote
                  post :replay
                  get :stats
                end
              end
              resources :ab_comparisons, only: [:index, :update]
              # Commercial radar: conversations that ended without a sale, plus
              # the ROI panel that turns the cost report into a business case.
              resources :opportunities, only: [:index, :update] do
                collection do
                  post :bulk_followup
                end
              end
            end
            post 'conversations/:conversation_id/suggestion', to: 'suggestions#create'
            post 'conversations/:conversation_id/summary', to: 'summaries#create'
            post 'rewrites', to: 'rewrites#create'
            resources :chat_threads, only: [:index, :show, :create, :update, :destroy] do
              resources :chat_messages, only: [:index, :create]
            end
            # O Gerente: audita os agentes DA CONTA, aponta o que quebrou com
            # evidência e propõe mudança que só entra em produção depois de um
            # humano aprovar. Uma controller só, e não `namespace`, porque o
            # `check_authorization` herdado deriva o model do nome da controller
            # e a política aqui precisa ser nomeada num lugar só.
            #
            # Cada rota nomeada à mão (`as:`) em vez de deixar o Rails derivar do
            # caminho: derivadas, "overview" e "checks" virariam nomes genéricos
            # dentro do namespace :ai, e o próximo módulo que precisar de um
            # `overview` colidiria com este no boot.
            scope :manager, controller: 'manager' do
              get 'overview', action: :overview, as: :manager_overview
              get 'suggestions', action: :suggestions, as: :manager_suggestions
              post 'suggestions/:id/approve', action: :approve, as: :manager_suggestion_approve
              post 'suggestions/:id/dismiss', action: :dismiss, as: :manager_suggestion_dismiss
              # Antes de POST runs, porque a tela mostra o preço da varredura
              # antes de alguém clicar em rodar.
              get 'runs/estimate', action: :estimate, as: :manager_run_estimate
              post 'runs', action: :create_run, as: :manager_runs
              get 'checks', action: :checks, as: :manager_checks
              patch 'checks/:key', action: :update_check, as: :manager_check
            end

            # O moderador de conversas: a aba que lê as conversas em vez dos
            # agentes. Controller separada porque a fronteira é de escrita, não
            # de tema: listar e estimar só leem, disparar a leitura gasta.
            #
            # `scans/:id` antes de qualquer coisa com `:id` solto, e `estimate`
            # antes de `scans`, pelo mesmo motivo do Gerente: a tela pede o preço
            # antes de alguém clicar em rodar.
            get 'manager/conversations', to: 'conversation_moderation#index', as: :manager_conversations
            scope 'manager/conversations', controller: 'conversation_moderation' do
              get 'estimate', action: :estimate, as: :manager_conversations_estimate
              get 'scans/:id', action: :show_scan, as: :manager_conversation_scan
              post 'scans', action: :create_scan, as: :manager_conversation_scans
            end
            resource :credits, only: [:show]
          end

          namespace :whatsapp do
            resource :authorization, only: [:create]
            scope :waha do
              post 'sessions', to: 'waha#create_session'
              get 'sessions/:session_name', to: 'waha#show_session'
              get 'sessions/:session_name/qr', to: 'waha#session_qr'
              post 'sessions/:session_name/connect', to: 'waha#connect_existing'
              post 'sessions/:session_name/logout', to: 'waha#logout_session'
              post 'sessions/:session_name/install_app', to: 'waha#install_app'
            end

            # "Meu WhatsApp": perfil e status do número conectado. A sessão WAHA
            # é sempre derivada de uma inbox da conta, nunca de um session_name
            # vindo do request, por isso estas rotas não carregam a sessão.
            get 'profile/inboxes', to: 'profile#inboxes'
            get 'profile', to: 'profile#show'
            put 'profile/name', to: 'profile#update_name'
            put 'profile/about', to: 'profile#update_about'
            put 'profile/picture', to: 'profile#update_picture'
            delete 'profile/picture', to: 'profile#delete_picture'

            # Status: rascunho, agendamento, publicação em várias conexões e
            # o histórico de cada entrega. Modelos são o texto reutilizável.
            resources :status_posts, only: [:index, :create, :update, :destroy] do
              post :publish, on: :member
              post :retry, on: :member
              post :duplicate, on: :member
              post :suggest, on: :collection
              get :stats, on: :collection
            end
            resources :status_templates, only: [:index, :create, :update, :destroy]
            resources :status_folders, only: [:index, :create, :update, :destroy]
            resources :status_campaigns, only: [:index, :show, :create, :update, :destroy] do
              member do
                post :activate
                post :pause
                get :preview
              end
            end
          end

          resources :webhooks, only: [:index, :create, :update, :destroy]
          namespace :integrations do
            resources :apps, only: [:index, :show]
            resources :hooks, only: [:show, :create, :update, :destroy] do
              member do
                post :process_event
              end
            end
            resource :slack, only: [:create, :update, :destroy], controller: 'slack' do
              member do
                get :list_all_channels
              end
            end
            resource :dyte, controller: 'dyte', only: [] do
              collection do
                post :create_a_meeting
                post :add_participant_to_meeting
              end
            end
            resource :shopify, controller: 'shopify', only: [:destroy] do
              collection do
                post :auth
                get :orders
              end
            end
            resource :woocommerce, controller: 'woocommerce', only: [:show, :create, :destroy] do
              collection do
                get :orders
                post :sync
              end
            end
            resource :belezaki, controller: 'belezaki', only: [] do
              collection do
                get :customer
                get :customers
                get :catalog
                post :sync_catalog
              end
            end
            resource :linear, controller: 'linear', only: [] do
              collection do
                delete :destroy
                get :teams
                get :team_entities
                post :create_issue
                post :link_issue
                post :unlink_issue
                get :search_issue
                get :linked_issues
              end
            end
            resource :notion, controller: 'notion', only: [] do
              collection do
                delete :destroy
              end
            end
          end
          resources :working_hours, only: [:update]

          resources :portals do
            member do
              patch :archive
              delete :logo
              post :send_instructions
              get :ssl_status
            end
            resources :categories do
              post :reorder, on: :collection
            end
            namespace :articles do
              resource :bulk_actions, only: [] do
                post :translate
                patch :update_status
                delete :delete_articles
              end
            end
            resources :articles do
              post :reorder, on: :collection
            end
          end

          resources :upload, only: [:create]
        end
      end
      # end of account scoped api routes
      # ----------------------------------

      # Not account scoped on purpose: one layout serves every tenant, and only
      # a super admin may write it.
      resource :sidebar_layout, only: [:update], controller: 'sidebar_layout'

      namespace :integrations do
        resources :webhooks, only: [:create]
      end

      # Frontend API endpoint to trigger SAML authentication flow
      post 'auth/saml_login', to: 'auth#saml_login'

      resource :profile, only: [:show, :update] do
        delete :avatar, on: :collection
        member do
          post :availability
          post :auto_offline
          put :set_active_account
          post :resend_confirmation
          post :reset_access_token
          # LGPD Art. 18 — direitos do titular
          post :accept_terms
          get :lgpd_export
          delete :lgpd_delete
          post :lgpd_cancel_delete
        end

        # MFA routes
        scope module: 'profile' do
          resource :workspace_summary, only: [:show]
          resource :mfa, controller: 'mfa', only: [:show, :create, :destroy] do
            post :verify
            post :backup_codes
          end
        end
      end

      resource :notification_subscriptions, only: [:create, :destroy]

      namespace :widget do
        resource :direct_uploads, only: [:create]
        resource :config, only: [:create]
        resources :campaigns, only: [:index]
        resources :events, only: [:create]
        resources :messages, only: [:index, :create, :update]
        resources :conversations, only: [:index, :create] do
          collection do
            post :destroy_custom_attributes
            post :set_custom_attributes
            post :update_last_seen
            post :toggle_typing
            post :transcript
            get  :toggle_status
          end
        end
        resource :contact, only: [:show, :update] do
          collection do
            post :destroy_custom_attributes
            patch :set_user
          end
        end
        resources :inbox_members, only: [:index]
        resources :labels, only: [:create, :destroy]
        namespace :integrations do
          resource :dyte, controller: 'dyte', only: [] do
            collection do
              post :add_participant_to_meeting
            end
          end
        end
      end
    end

    namespace :v2 do
      resources :accounts, only: [:create] do
        scope module: :accounts do
          resources :summary_reports, only: [] do
            collection do
              get :agent
              get :team
              get :inbox
              get :label
              get :channel
            end
          end
          resources :reports, only: [:index] do
            collection do
              get :summary
              get :bot_summary
              get :agents
              get :inboxes
              get :labels
              get :teams
              get :conversations
              get :conversations_summary
              get :conversation_traffic
              get :bot_metrics
              get :inbox_label_matrix
              get :first_response_time_distribution
              get :outgoing_messages_count
              get :ad_leads
              get :dashboard
            end
          end
          resource :year_in_review, only: [:show]
          resources :live_reports, only: [] do
            collection do
              get :conversation_metrics
              get :grouped_conversation_metrics
            end
          end
        end
      end

      # Public Kanban API v2 — Bearer-token authenticated, account-scoped
      # by the token itself (no `/accounts/:id` URL prefix). Routes are
      # intentionally flat + JSON-only to mirror Stripe/Linear/Notion
      # public APIs and stay drop-in for n8n/Zapier/Make consumers.
      # Lives inside the existing `namespace :api / namespace :v2` block,
      # so we mount under `kanban` directly (no nested `v2` namespace).
      namespace :kanban do
        resources :funnels do
          resources :stages
        end
        resources :tasks do
          member do
            post :move
          end
        end
      end

      # Public Tasks API v2 — same Bearer scheme as the kanban API,
      # surfaced as flat `/api/v2/tasks/*` routes. Mounted directly
      # inside `namespace :v2` (no nested namespace) so the URL stays
      # one segment shorter for the integration audience.
      resources :tasks, only: [:index, :show, :create, :update, :destroy] do
        member do
          post :assign
          post :complete
        end
      end
    end
  end

  if ChatwootApp.enterprise?
    namespace :enterprise, defaults: { format: 'json' } do
      namespace :api do
        namespace :v1 do
          resources :accounts do
            member do
              post :checkout
              post :subscription
              get :limits
              post :toggle_deletion
              post :topup_checkout
            end
          end
        end
      end

      post 'webhooks/stripe', to: 'webhooks/stripe#process_payload'
      post 'webhooks/firecrawl', to: 'webhooks/firecrawl#process_payload'
    end
  end

  # ----------------------------------------------------------------------
  # Routes for platform APIs
  namespace :platform, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :users, only: [:create, :show, :update, :destroy] do
          member do
            get :login
            post :token
          end
        end
        resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
          delete :avatar, on: :member
        end
        resources :accounts, only: [:index, :create, :show, :update, :destroy] do
          resources :account_users, only: [:index, :create] do
            collection do
              delete :destroy
            end
          end
          resources :email_channel_migrations, only: [:create]
        end
      end
    end
  end

  # ----------------------------------------------------------------------
  # Routes for inbox APIs Exposed to contacts
  namespace :public, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :inboxes do
          scope module: :inboxes do
            resources :contacts, only: [:create, :show, :update] do
              resources :conversations, only: [:index, :create, :show] do
                member do
                  post :toggle_status
                  post :toggle_typing
                  post :update_last_seen
                end

                resources :messages, only: [:index, :create, :update]
              end
            end
          end
        end

        resources :csat_survey, only: [:show, :update]
      end
    end
  end

  get 'hc/:slug', to: 'public/api/v1/portals#show'
  get 'hc/:slug/sitemap.xml', to: 'public/api/v1/portals#sitemap'
  get 'hc/:slug/:locale', to: 'public/api/v1/portals#show'
  get 'hc/:slug/:locale/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/:locale/categories', to: 'public/api/v1/portals/categories#index'
  get 'hc/:slug/:locale/categories/:category_slug', to: 'public/api/v1/portals/categories#show'
  get 'hc/:slug/:locale/categories/:category_slug/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/articles/:article_slug.png', to: 'public/api/v1/portals/articles#tracking_pixel'
  get 'hc/:slug/articles/:article_slug', to: 'public/api/v1/portals/articles#show'

  # ----------------------------------------------------------------------
  # Used in mailer templates
  resource :app, only: [:index] do
    resources :accounts do
      resources :conversations, only: [:show]
    end
  end

  # ----------------------------------------------------------------------
  # Routes for channel integrations
  mount Facebook::Messenger::Server, at: 'bot'
  get 'webhooks/twitter', to: 'api/v1/webhooks#twitter_crc'
  post 'webhooks/twitter', to: 'api/v1/webhooks#twitter_events'
  post 'webhooks/line/:line_channel_id', to: 'webhooks/line#process_payload'
  post 'webhooks/telegram/:bot_token', to: 'webhooks/telegram#process_payload'
  post 'webhooks/sms/:phone_number', to: 'webhooks/sms#process_payload'
  get 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#verify'
  post 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#process_payload'
  post 'webhooks/waha', to: 'webhooks/waha#process_payload'
  post 'webhooks/waha/:session_name', to: 'webhooks/waha#process_payload'
  get 'webhooks/instagram', to: 'webhooks/instagram#verify'
  post 'webhooks/instagram', to: 'webhooks/instagram#events'
  post 'webhooks/tiktok', to: 'webhooks/tiktok#events'
  post 'webhooks/shopify', to: 'webhooks/shopify#events'
  post 'webhooks/woocommerce/:token', to: 'webhooks/woocommerce#create'

  namespace :twitter do
    resource :callback, only: [:show]
  end

  namespace :linear do
    resource :callback, only: [:show]
  end

  namespace :shopify do
    resource :callback, only: [:show]
  end

  namespace :twilio do
    resources :callback, only: [:create]
    resources :delivery_status, only: [:create]

    if ChatwootApp.enterprise?
      post 'voice/call/:phone', to: 'voice#call_twiml', as: :voice_call
      post 'voice/status/:phone', to: 'voice#status', as: :voice_status
      post 'voice/conference_status/:phone', to: 'voice#conference_status', as: :voice_conference_status
      post 'voice/recording_status/:phone', to: 'voice#recording_status', as: :voice_recording_status
    end
  end

  get 'microsoft/callback', to: 'microsoft/callbacks#show'
  get 'google/callback', to: 'google/callbacks#show'
  # Scheduling has its own callback because it has its own grant: the inbox one
  # above asks for mailbox access, and the agent must never be handed that.
  get 'ai/calendar/google/callback', to: 'ai/calendar/google_callbacks#show'
  get 'instagram/callback', to: 'instagram/callbacks#show'
  get 'tiktok/callback', to: 'tiktok/callbacks#show'
  get 'notion/callback', to: 'notion/callbacks#show'
  # Sign-in with the univerhub account (OpenID Connect).
  get 'univerhub/login', to: 'univerhub/logins#new'
  get 'univerhub/callback', to: 'univerhub/logins#show'
  # ----------------------------------------------------------------------
  # Routes for external service verifications
  get '.well-known/assetlinks.json' => 'android_app#assetlinks'
  get '.well-known/apple-app-site-association' => 'apple_app#site_association'
  get '.well-known/microsoft-identity-association.json' => 'microsoft#identity_association'
  get '.well-known/cf-custom-hostname-challenge/:id', to: 'custom_domains#verify'

  # ----------------------------------------------------------------------
  # Internal Monitoring Routes
  require 'sidekiq/web'
  require 'sidekiq/cron/web'

  devise_for :super_admins, path: 'super_admin', controllers: { sessions: 'super_admin/devise/sessions' }
  devise_scope :super_admin do
    get 'super_admin/logout', to: 'super_admin/devise/sessions#destroy'
    namespace :super_admin do
      root to: 'dashboard#index'

      resource :app_config, only: [:show, :create]
      resource :push_diagnostics, only: [:show, :create] do
        post :destroy_subscriptions, on: :collection
      end

      # order of resources affect the order of sidebar navigation in super admin
      resources :accounts, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        post :seed, on: :member
        post :reset_cache, on: :member
        post :apply_vertical_template, on: :member
      end
      resources :verticals, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :vertical_statuses, only: [:index, :new, :create, :show, :edit, :update, :destroy]

      resources :users, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end

      resources :access_tokens, only: [:index, :show]
      resources :installation_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :agent_bots, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      resources :platform_apps, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :platform_banners
      resource :instance_status, only: [:show]

      resource :settings, only: [:show] do
        get :refresh, on: :collection
      end

      # resources that doesn't appear in primary navigation in super admin
      resources :account_users, only: [:new, :create, :show, :destroy]
    end
    authenticated :super_admin do
      mount Sidekiq::Web => '/monitoring/sidekiq'
    end
  end

  namespace :installation do
    get 'onboarding', to: 'onboarding#index'
    post 'onboarding', to: 'onboarding#create'
  end

  # ---------------------------------------------------------------------
  # Routes for swagger docs
  get '/swagger/*path', to: 'swagger#respond'
  get '/swagger', to: 'swagger#respond'

  # ----------------------------------------------------------------------
  # Routes for testing
  resources :widget_tests, only: [:index] unless Rails.env.production?
end
