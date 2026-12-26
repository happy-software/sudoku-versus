# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_26_193216) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "ahoy_events", force: :cascade do |t|
    t.bigint "visit_id"
    t.string "name"
    t.jsonb "properties"
    t.datetime "time"
    t.index ["name", "time"], name: "index_ahoy_events_on_name_and_time"
    t.index ["properties"], name: "index_ahoy_events_on_properties", opclass: :jsonb_path_ops, using: :gin
    t.index ["visit_id"], name: "index_ahoy_events_on_visit_id"
  end

  create_table "ahoy_visits", force: :cascade do |t|
    t.string "visit_token"
    t.string "visitor_token"
    t.string "ip"
    t.text "user_agent"
    t.text "referrer"
    t.string "referring_domain"
    t.text "landing_page"
    t.string "browser"
    t.string "os"
    t.string "device_type"
    t.string "country"
    t.string "region"
    t.string "city"
    t.float "latitude"
    t.float "longitude"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_term"
    t.string "utm_content"
    t.string "utm_campaign"
    t.string "app_version"
    t.string "os_version"
    t.string "platform"
    t.datetime "started_at"
    t.index ["visit_token"], name: "index_ahoy_visits_on_visit_token", unique: true
    t.index ["visitor_token", "started_at"], name: "index_ahoy_visits_on_visitor_token_and_started_at"
  end

  create_table "daily_attempts", force: :cascade do |t|
    t.bigint "daily_puzzle_id", null: false
    t.uuid "uuid", null: false
    t.uuid "session_uuid", null: false
    t.string "player_name"
    t.jsonb "submissions", default: [], null: false
    t.datetime "started_at", null: false
    t.datetime "finished_at"
    t.integer "elapsed_seconds"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["daily_puzzle_id", "elapsed_seconds"], name: "index_daily_attempts_on_daily_puzzle_id_and_elapsed_seconds"
    t.index ["daily_puzzle_id", "session_uuid"], name: "index_daily_attempts_on_daily_puzzle_id_and_session_uuid", unique: true
    t.index ["uuid"], name: "index_daily_attempts_on_uuid", unique: true
  end

  create_table "daily_puzzles", force: :cascade do |t|
    t.date "puzzle_date", null: false
    t.string "difficulty_level", null: false
    t.jsonb "starting_board", null: false
    t.jsonb "solution", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["puzzle_date", "difficulty_level"], name: "index_daily_puzzles_on_puzzle_date_and_difficulty_level", unique: true
  end

  create_table "games", force: :cascade do |t|
    t.uuid "uuid"
    t.string "player_number"
    t.string "player_name"
    t.jsonb "submissions"
    t.bigint "match_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "session_uuid"
    t.index ["match_id"], name: "index_games_on_match_id"
  end

  create_table "matches", force: :cascade do |t|
    t.jsonb "solution"
    t.jsonb "starting_board"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "player_1_name"
    t.string "player_2_name"
    t.string "difficulty_level"
    t.datetime "started_at"
    t.datetime "ended_at"
    t.uuid "match_key"
    t.bigint "previous_match_id"
    t.index ["previous_match_id"], name: "index_matches_on_previous_match_id"
  end

  create_table "puzzle_templates", force: :cascade do |t|
    t.string "difficulty_level", null: false
    t.jsonb "starting_board", null: false
    t.jsonb "solution", null: false
    t.integer "score", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["difficulty_level"], name: "index_puzzle_templates_on_difficulty_level"
  end

  create_table "rematch_requests", force: :cascade do |t|
    t.bigint "challenger_game_id", null: false
    t.bigint "challengee_game_id", null: false
    t.bigint "match_id", null: false
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["challengee_game_id"], name: "index_rematch_requests_on_challengee_game_id"
    t.index ["challenger_game_id"], name: "index_rematch_requests_on_challenger_game_id"
    t.index ["match_id"], name: "index_rematch_requests_on_match_id"
  end

  add_foreign_key "daily_attempts", "daily_puzzles"
  add_foreign_key "matches", "matches", column: "previous_match_id"
  add_foreign_key "rematch_requests", "games", column: "challengee_game_id"
  add_foreign_key "rematch_requests", "games", column: "challenger_game_id"
  add_foreign_key "rematch_requests", "matches"
end
