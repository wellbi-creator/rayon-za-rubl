export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.1"
  }
  public: {
    Tables: {
      admin_audit_log: {
        Row: {
          action: string
          admin_user_id: string
          created_at: string
          id: number
          metadata: NonNullable<Json>
          reason: string | null
          result: string
          target_user_id: string | null
        }
        ComputedFields: never
        Insert: {
          action: string
          admin_user_id: string
          created_at?: string
          id?: never
          metadata?: NonNullable<Json>
          reason?: string | null
          result?: string
          target_user_id?: string | null
        }
        Update: {
          action?: string
          admin_user_id?: string
          created_at?: string
          id?: never
          metadata?: NonNullable<Json>
          reason?: string | null
          result?: string
          target_user_id?: string | null
        }
        Relationships: []
      }
      admin_notifications: {
        Row: {
          body: string
          created_at: string
          id: number
          kind: string
          read_at: string | null
          target_user_id: string | null
          title: string
        }
        ComputedFields: never
        Insert: {
          body: string
          created_at?: string
          id?: never
          kind: string
          read_at?: string | null
          target_user_id?: string | null
          title: string
        }
        Update: {
          body?: string
          created_at?: string
          id?: never
          kind?: string
          read_at?: string | null
          target_user_id?: string | null
          title?: string
        }
        Relationships: []
      }
      admin_object_drafts: {
        Row: {
          created_at: string
          created_by: string
          id: string
          object_id: string
          object_type: string
          payload: NonNullable<Json>
          published_at: string | null
          status: string
          updated_at: string
          updated_by: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by: string
          id?: string
          object_id: string
          object_type: string
          payload: NonNullable<Json>
          published_at?: string | null
          status?: string
          updated_at?: string
          updated_by: string
        }
        Update: {
          created_at?: string
          created_by?: string
          id?: string
          object_id?: string
          object_type?: string
          payload?: NonNullable<Json>
          published_at?: string | null
          status?: string
          updated_at?: string
          updated_by?: string
        }
        Relationships: []
      }
      admin_users: {
        Row: {
          created_at: string
          created_by: string | null
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by?: string | null
          role: string
          user_id: string
        }
        Update: {
          created_at?: string
          created_by?: string | null
          role?: string
          user_id?: string
        }
        Relationships: []
      }
      car_listings: {
        Row: {
          car_id: string
          closed_at: string | null
          created_at: string
          id: string
          price: number
          seller_id: string
          status: string
        }
        ComputedFields: never
        Insert: {
          car_id: string
          closed_at?: string | null
          created_at?: string
          id?: string
          price: number
          seller_id: string
          status?: string
        }
        Update: {
          car_id?: string
          closed_at?: string | null
          created_at?: string
          id?: string
          price?: number
          seller_id?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "car_listings_car_id_fkey"
            columns: ["car_id"]
            isOneToOne: false
            referencedRelation: "player_cars"
            referencedColumns: ["id"]
          },
        ]
      }
      car_trades: {
        Row: {
          buyer_id: string
          car_id: string
          commission: number
          created_at: string
          id: string
          listing_id: string
          price: number
          seller_id: string
          seller_profit: number
        }
        ComputedFields: never
        Insert: {
          buyer_id: string
          car_id: string
          commission: number
          created_at?: string
          id?: string
          listing_id: string
          price: number
          seller_id: string
          seller_profit: number
        }
        Update: {
          buyer_id?: string
          car_id?: string
          commission?: number
          created_at?: string
          id?: string
          listing_id?: string
          price?: number
          seller_id?: string
          seller_profit?: number
        }
        Relationships: [
          {
            foreignKeyName: "car_trades_listing_id_fkey"
            columns: ["listing_id"]
            isOneToOne: true
            referencedRelation: "car_listings"
            referencedColumns: ["id"]
          },
        ]
      }
      cat_business: {
        Row: {
          cost: number
          description: string
          icon: string
          id: string
          income_per_hour: number
          is_active: boolean
          min_level: number
          name: string
        }
        ComputedFields: never
        Insert: {
          cost: number
          description?: string
          icon?: string
          id: string
          income_per_hour: number
          is_active?: boolean
          min_level?: number
          name: string
        }
        Update: {
          cost?: number
          description?: string
          icon?: string
          id?: string
          income_per_hour?: number
          is_active?: boolean
          min_level?: number
          name?: string
        }
        Relationships: []
      }
      cat_cars: {
        Row: {
          body_style: string
          class: string
          color: string
          hp: number
          id: string
          is_active: boolean
          name: string
          price: number
        }
        ComputedFields: never
        Insert: {
          body_style?: string
          class: string
          color?: string
          hp: number
          id: string
          is_active?: boolean
          name: string
          price: number
        }
        Update: {
          body_style?: string
          class?: string
          color?: string
          hp?: number
          id?: string
          is_active?: boolean
          name?: string
          price?: number
        }
        Relationships: []
      }
      cat_daily: {
        Row: {
          day: number
          label: string
          money: number
          tool_up: boolean
          unlock: Json | null
          xp: number
        }
        ComputedFields: never
        Insert: {
          day: number
          label: string
          money?: number
          tool_up?: boolean
          unlock?: Json | null
          xp?: number
        }
        Update: {
          day?: number
          label?: string
          money?: number
          tool_up?: boolean
          unlock?: Json | null
          xp?: number
        }
        Relationships: []
      }
      cat_district: {
        Row: {
          cost: number
          id: string
          min_level: number
          minutes: number
          name: string
          rep: number
          xp: number
        }
        ComputedFields: never
        Insert: {
          cost: number
          id: string
          min_level?: number
          minutes: number
          name: string
          rep?: number
          xp?: number
        }
        Update: {
          cost?: number
          id?: string
          min_level?: number
          minutes?: number
          name?: string
          rep?: number
          xp?: number
        }
        Relationships: []
      }
      cat_properties: {
        Row: {
          flats: number
          id: string
          is_active: boolean
          is_story: boolean
          kind: string
          name: string
          price: number
          rent_per_hour: number
          slots: number
          tier: string
        }
        ComputedFields: never
        Insert: {
          flats?: number
          id: string
          is_active?: boolean
          is_story?: boolean
          kind: string
          name: string
          price: number
          rent_per_hour?: number
          slots?: number
          tier: string
        }
        Update: {
          flats?: number
          id?: string
          is_active?: boolean
          is_story?: boolean
          kind?: string
          name?: string
          price?: number
          rent_per_hour?: number
          slots?: number
          tier?: string
        }
        Relationships: []
      }
      cat_rep_levels: {
        Row: {
          level: number
          money: number
          name: string
          need: number
          unlock: Json | null
        }
        ComputedFields: never
        Insert: {
          level: number
          money?: number
          name: string
          need: number
          unlock?: Json | null
        }
        Update: {
          level?: number
          money?: number
          name?: string
          need?: number
          unlock?: Json | null
        }
        Relationships: []
      }
      cat_streak_bonus: {
        Row: {
          money: number
          streak: number
          unlock: Json | null
        }
        ComputedFields: never
        Insert: {
          money?: number
          streak: number
          unlock?: Json | null
        }
        Update: {
          money?: number
          streak?: number
          unlock?: Json | null
        }
        Relationships: []
      }
      cat_tasks: {
        Row: {
          category: string
          description: string
          enabled: boolean
          id: string
          metric: string
          name: string
          reward: number
          target: number
          xp: number
        }
        ComputedFields: never
        Insert: {
          category: string
          description?: string
          enabled?: boolean
          id: string
          metric: string
          name: string
          reward: number
          target: number
          xp?: number
        }
        Update: {
          category?: string
          description?: string
          enabled?: boolean
          id?: string
          metric?: string
          name?: string
          reward?: number
          target?: number
          xp?: number
        }
        Relationships: []
      }
      cat_tools: {
        Row: {
          base_price: number
          category: string
          id: string
          name: string
        }
        ComputedFields: never
        Insert: {
          base_price: number
          category: string
          id: string
          name: string
        }
        Update: {
          base_price?: number
          category?: string
          id?: string
          name?: string
        }
        Relationships: []
      }
      cat_works: {
        Row: {
          cost: number
          description: string
          id: string
          minutes: number
          name: string
          property_id: string
          requires: string | null
          sort: number
          tool: string
          xp: number
        }
        ComputedFields: never
        Insert: {
          cost: number
          description?: string
          id: string
          minutes: number
          name: string
          property_id: string
          requires?: string | null
          sort?: number
          tool: string
          xp?: number
        }
        Update: {
          cost?: number
          description?: string
          id?: string
          minutes?: number
          name?: string
          property_id?: string
          requires?: string | null
          sort?: number
          tool?: string
          xp?: number
        }
        Relationships: [
          {
            foreignKeyName: "cat_works_property_id_fkey"
            columns: ["property_id"]
            isOneToOne: false
            referencedRelation: "cat_properties"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cat_works_requires_fkey"
            columns: ["requires"]
            isOneToOne: false
            referencedRelation: "cat_works"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cat_works_tool_fkey"
            columns: ["tool"]
            isOneToOne: false
            referencedRelation: "cat_tools"
            referencedColumns: ["id"]
          },
        ]
      }
      game_config: {
        Row: {
          key: string
          value: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          key: string
          value: NonNullable<Json>
        }
        Update: {
          key?: string
          value?: NonNullable<Json>
        }
        Relationships: []
      }
      notifications: {
        Row: {
          body: string
          created_at: string
          from_name: string
          id: string
          kind: string
          read_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          body: string
          created_at?: string
          from_name: string
          id?: string
          kind: string
          read_at?: string | null
          user_id: string
        }
        Update: {
          body?: string
          created_at?: string
          from_name?: string
          id?: string
          kind?: string
          read_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      player_achievement_shelf: {
        Row: {
          achievement_id: string
          slot: number
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          achievement_id: string
          slot: number
          updated_at?: string
          user_id: string
        }
        Update: {
          achievement_id?: string
          slot?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_achievement_shelf_earned_fk"
            columns: ["user_id", "achievement_id"]
            isOneToOne: true
            referencedRelation: "player_achievements"
            referencedColumns: ["user_id", "achievement_id"]
          },
        ]
      }
      player_achievements: {
        Row: {
          achievement_id: string
          earned_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          achievement_id: string
          earned_at?: string
          user_id: string
        }
        Update: {
          achievement_id?: string
          earned_at?: string
          user_id?: string
        }
        Relationships: []
      }
      player_bans: {
        Row: {
          banned_by: string
          banned_until: string | null
          created_at: string
          reason: string
          revoke_reason: string | null
          revoked_at: string | null
          revoked_by: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          banned_by: string
          banned_until?: string | null
          created_at?: string
          reason: string
          revoke_reason?: string | null
          revoked_at?: string | null
          revoked_by?: string | null
          user_id: string
        }
        Update: {
          banned_by?: string
          banned_until?: string | null
          created_at?: string
          reason?: string
          revoke_reason?: string | null
          revoked_at?: string | null
          revoked_by?: string | null
          user_id?: string
        }
        Relationships: []
      }
      player_business: {
        Row: {
          biz_id: string
          level: number
          opened_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          biz_id: string
          level: number
          opened_at?: string
          user_id: string
        }
        Update: {
          biz_id?: string
          level?: number
          opened_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_business_biz_id_fkey"
            columns: ["biz_id"]
            isOneToOne: false
            referencedRelation: "cat_business"
            referencedColumns: ["id"]
          },
        ]
      }
      player_cars: {
        Row: {
          condition: number
          created_at: string
          garage_id: string | null
          id: string
          invested: number
          model_id: string
          owner_id: string
          status: string
        }
        ComputedFields: never
        Insert: {
          condition?: number
          created_at?: string
          garage_id?: string | null
          id?: string
          invested?: number
          model_id: string
          owner_id: string
          status?: string
        }
        Update: {
          condition?: number
          created_at?: string
          garage_id?: string | null
          id?: string
          invested?: number
          model_id?: string
          owner_id?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_cars_garage_id_fkey"
            columns: ["garage_id"]
            isOneToOne: false
            referencedRelation: "cat_properties"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "player_cars_model_id_fkey"
            columns: ["model_id"]
            isOneToOne: false
            referencedRelation: "cat_cars"
            referencedColumns: ["id"]
          },
        ]
      }
      player_daily: {
        Row: {
          base: NonNullable<Json>
          day: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          base: NonNullable<Json>
          day: string
          user_id: string
        }
        Update: {
          base?: NonNullable<Json>
          day?: string
          user_id?: string
        }
        Relationships: []
      }
      player_district: {
        Row: {
          ends_at: string
          finished_at: string | null
          obj_id: string
          started_at: string
          status: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          ends_at: string
          finished_at?: string | null
          obj_id: string
          started_at?: string
          status: string
          user_id: string
        }
        Update: {
          ends_at?: string
          finished_at?: string | null
          obj_id?: string
          started_at?: string
          status?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_district_obj_id_fkey"
            columns: ["obj_id"]
            isOneToOne: false
            referencedRelation: "cat_district"
            referencedColumns: ["id"]
          },
        ]
      }
      player_event_state: {
        Row: {
          active_event_id: string | null
          next_event_at: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          active_event_id?: string | null
          next_event_at?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          active_event_id?: string | null
          next_event_at?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      player_minigame_runs: {
        Row: {
          completed_at: string | null
          game_id: string
          id: string
          reward: number
          score: number | null
          started_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          completed_at?: string | null
          game_id: string
          id?: string
          reward?: number
          score?: number | null
          started_at?: string
          user_id: string
        }
        Update: {
          completed_at?: string | null
          game_id?: string
          id?: string
          reward?: number
          score?: number | null
          started_at?: string
          user_id?: string
        }
        Relationships: []
      }
      player_properties: {
        Row: {
          acquired_at: string
          property_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          acquired_at?: string
          property_id: string
          user_id: string
        }
        Update: {
          acquired_at?: string
          property_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_properties_property_id_fkey"
            columns: ["property_id"]
            isOneToOne: false
            referencedRelation: "cat_properties"
            referencedColumns: ["id"]
          },
        ]
      }
      player_racing_records: {
        Row: {
          best_coins_count: number
          best_coins_value: number
          best_distance_m: number
          best_elapsed_ms: number | null
          best_medal: string | null
          best_reward: number
          difficulty: string
          mode: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          best_coins_count?: number
          best_coins_value?: number
          best_distance_m?: number
          best_elapsed_ms?: number | null
          best_medal?: string | null
          best_reward?: number
          difficulty: string
          mode: string
          updated_at?: string
          user_id: string
        }
        Update: {
          best_coins_count?: number
          best_coins_value?: number
          best_distance_m?: number
          best_elapsed_ms?: number | null
          best_medal?: string | null
          best_reward?: number
          difficulty?: string
          mode?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      player_racing_results: {
        Row: {
          bonuses_count: number
          coins_count: number
          coins_value: number
          collisions: number
          created_at: string
          difficulty: string
          distance_m: number
          elapsed_ms: number
          id: string
          medal: string | null
          mode: string
          reward: number
          session_id: string
          successful: boolean
          user_id: string
        }
        ComputedFields: never
        Insert: {
          bonuses_count?: number
          coins_count?: number
          coins_value?: number
          collisions?: number
          created_at?: string
          difficulty: string
          distance_m?: number
          elapsed_ms?: number
          id?: string
          medal?: string | null
          mode: string
          reward?: number
          session_id: string
          successful?: boolean
          user_id: string
        }
        Update: {
          bonuses_count?: number
          coins_count?: number
          coins_value?: number
          collisions?: number
          created_at?: string
          difficulty?: string
          distance_m?: number
          elapsed_ms?: number
          id?: string
          medal?: string | null
          mode?: string
          reward?: number
          session_id?: string
          successful?: boolean
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_racing_results_session_id_fkey"
            columns: ["session_id"]
            isOneToOne: true
            referencedRelation: "player_racing_sessions"
            referencedColumns: ["id"]
          },
        ]
      }
      player_racing_sessions: {
        Row: {
          car_class: string
          car_condition: number
          car_hp: number
          car_id: string | null
          car_model_id: string
          difficulty: string
          expires_at: string
          finished_at: string | null
          id: string
          mode: string
          paused_at: string | null
          paused_total_ms: number
          result: NonNullable<Json>
          reward: number
          started_at: string
          status: string
          track_id: string
          user_id: string
          world: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          car_class: string
          car_condition: number
          car_hp: number
          car_id?: string | null
          car_model_id: string
          difficulty: string
          expires_at: string
          finished_at?: string | null
          id?: string
          mode: string
          paused_at?: string | null
          paused_total_ms?: number
          result?: NonNullable<Json>
          reward?: number
          started_at?: string
          status?: string
          track_id: string
          user_id: string
          world?: NonNullable<Json>
        }
        Update: {
          car_class?: string
          car_condition?: number
          car_hp?: number
          car_id?: string | null
          car_model_id?: string
          difficulty?: string
          expires_at?: string
          finished_at?: string | null
          id?: string
          mode?: string
          paused_at?: string | null
          paused_total_ms?: number
          result?: NonNullable<Json>
          reward?: number
          started_at?: string
          status?: string
          track_id?: string
          user_id?: string
          world?: NonNullable<Json>
        }
        Relationships: [
          {
            foreignKeyName: "player_racing_sessions_car_id_fkey"
            columns: ["car_id"]
            isOneToOne: false
            referencedRelation: "player_cars"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "player_racing_sessions_track_id_fkey"
            columns: ["track_id"]
            isOneToOne: false
            referencedRelation: "racing_tracks"
            referencedColumns: ["id"]
          },
        ]
      }
      player_racing_statistics: {
        Row: {
          coins_best_value: number
          endless_best_coin_value: number
          endless_best_distance: number
          time_best_ms: number | null
          time_trials_completed: number
          total_coin_value: number
          total_coins: number
          total_collisions: number
          total_distance_m: number
          total_rewards: number
          total_runs: number
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          coins_best_value?: number
          endless_best_coin_value?: number
          endless_best_distance?: number
          time_best_ms?: number | null
          time_trials_completed?: number
          total_coin_value?: number
          total_coins?: number
          total_collisions?: number
          total_distance_m?: number
          total_rewards?: number
          total_runs?: number
          updated_at?: string
          user_id: string
        }
        Update: {
          coins_best_value?: number
          endless_best_coin_value?: number
          endless_best_distance?: number
          time_best_ms?: number | null
          time_trials_completed?: number
          total_coin_value?: number
          total_coins?: number
          total_collisions?: number
          total_distance_m?: number
          total_rewards?: number
          total_runs?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      player_random_events: {
        Row: {
          choice_index: number | null
          cost: number
          created_at: string
          event_key: number
          id: string
          rep: number
          resolved_at: string | null
          reward: number
          user_id: string
          xp: number
        }
        ComputedFields: never
        Insert: {
          choice_index?: number | null
          cost?: number
          created_at?: string
          event_key: number
          id?: string
          rep?: number
          resolved_at?: string | null
          reward?: number
          user_id: string
          xp?: number
        }
        Update: {
          choice_index?: number | null
          cost?: number
          created_at?: string
          event_key?: number
          id?: string
          rep?: number
          resolved_at?: string | null
          reward?: number
          user_id?: string
          xp?: number
        }
        Relationships: []
      }
      player_rep_claims: {
        Row: {
          claimed_at: string
          level: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          claimed_at?: string
          level: number
          user_id: string
        }
        Update: {
          claimed_at?: string
          level?: number
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_rep_claims_level_fkey"
            columns: ["level"]
            isOneToOne: false
            referencedRelation: "cat_rep_levels"
            referencedColumns: ["level"]
          },
        ]
      }
      player_reward_history: {
        Row: {
          created_at: string
          day: string
          detail: NonNullable<Json>
          id: string
          kind: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          day: string
          detail?: NonNullable<Json>
          id?: string
          kind: string
          user_id: string
        }
        Update: {
          created_at?: string
          day?: string
          detail?: NonNullable<Json>
          id?: string
          kind?: string
          user_id?: string
        }
        Relationships: []
      }
      player_state: {
        Row: {
          balance: number
          created_at: string
          events_solved: number
          lifetime_earned: number
          materials_spent: number
          night_visit_at: string | null
          rent_cursor: string
          rep_bonus: number
          talks: number
          tool_purchases: number
          tutorial: number
          updated_at: string
          user_id: string
          xp: number
        }
        ComputedFields: never
        Insert: {
          balance?: number
          created_at?: string
          events_solved?: number
          lifetime_earned?: number
          materials_spent?: number
          night_visit_at?: string | null
          rent_cursor?: string
          rep_bonus?: number
          talks?: number
          tool_purchases?: number
          tutorial?: number
          updated_at?: string
          user_id: string
          xp?: number
        }
        Update: {
          balance?: number
          created_at?: string
          events_solved?: number
          lifetime_earned?: number
          materials_spent?: number
          night_visit_at?: string | null
          rent_cursor?: string
          rep_bonus?: number
          talks?: number
          tool_purchases?: number
          tutorial?: number
          updated_at?: string
          user_id?: string
          xp?: number
        }
        Relationships: []
      }
      player_streak: {
        Row: {
          best: number
          last_day: string | null
          streak: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          best?: number
          last_day?: string | null
          streak?: number
          user_id: string
        }
        Update: {
          best?: number
          last_day?: string | null
          streak?: number
          user_id?: string
        }
        Relationships: []
      }
      player_task_claims: {
        Row: {
          claimed_at: string
          period: string
          task_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          claimed_at?: string
          period?: string
          task_id: string
          user_id: string
        }
        Update: {
          claimed_at?: string
          period?: string
          task_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_task_claims_task_id_fkey"
            columns: ["task_id"]
            isOneToOne: false
            referencedRelation: "cat_tasks"
            referencedColumns: ["id"]
          },
        ]
      }
      player_tools: {
        Row: {
          level: number
          tool_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          level: number
          tool_id: string
          user_id: string
        }
        Update: {
          level?: number
          tool_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_tools_tool_id_fkey"
            columns: ["tool_id"]
            isOneToOne: false
            referencedRelation: "cat_tools"
            referencedColumns: ["id"]
          },
        ]
      }
      player_unlocks: {
        Row: {
          consumed_at: string | null
          created_at: string
          id: string
          kind: string
          ref: string
          source: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          consumed_at?: string | null
          created_at?: string
          id?: string
          kind: string
          ref: string
          source: string
          user_id: string
        }
        Update: {
          consumed_at?: string | null
          created_at?: string
          id?: string
          kind?: string
          ref?: string
          source?: string
          user_id?: string
        }
        Relationships: []
      }
      player_works: {
        Row: {
          cost_paid: number
          ends_at: string
          finished_at: string | null
          started_at: string
          status: string
          user_id: string
          work_id: string
        }
        ComputedFields: never
        Insert: {
          cost_paid: number
          ends_at: string
          finished_at?: string | null
          started_at?: string
          status: string
          user_id: string
          work_id: string
        }
        Update: {
          cost_paid?: number
          ends_at?: string
          finished_at?: string | null
          started_at?: string
          status?: string
          user_id?: string
          work_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_works_work_id_fkey"
            columns: ["work_id"]
            isOneToOne: false
            referencedRelation: "cat_works"
            referencedColumns: ["id"]
          },
        ]
      }
      profile_ratings: {
        Row: {
          created_at: string
          profile_id: string
          updated_at: string
          value: number
          voter_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          profile_id: string
          updated_at?: string
          value: number
          voter_id: string
        }
        Update: {
          created_at?: string
          profile_id?: string
          updated_at?: string
          value?: number
          voter_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "profile_ratings_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "profile_ratings_voter_id_fkey"
            columns: ["voter_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profile_visits: {
        Row: {
          first_seen_at: string
          id: number
          last_seen_at: string
          profile_id: string
          visit_count: number
          visit_day: string
          visitor_id: string
        }
        ComputedFields: never
        Insert: {
          first_seen_at?: string
          id?: never
          last_seen_at?: string
          profile_id: string
          visit_count?: number
          visit_day?: string
          visitor_id: string
        }
        Update: {
          first_seen_at?: string
          id?: never
          last_seen_at?: string
          profile_id?: string
          visit_count?: number
          visit_day?: string
          visitor_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "profile_visits_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "profile_visits_visitor_id_fkey"
            columns: ["visitor_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_data: string | null
          avatar_frame: string | null
          avatar_kind: string
          bio: string
          created_at: string
          display_name: string | null
          equipped_title: string | null
          first_name: string | null
          id: string
          last_seen: string
          photo_url: string | null
          tg_id: number
          updated_at: string
          username: string | null
        }
        ComputedFields: never
        Insert: {
          avatar_data?: string | null
          avatar_frame?: string | null
          avatar_kind?: string
          bio?: string
          created_at?: string
          display_name?: string | null
          equipped_title?: string | null
          first_name?: string | null
          id: string
          last_seen?: string
          photo_url?: string | null
          tg_id: number
          updated_at?: string
          username?: string | null
        }
        Update: {
          avatar_data?: string | null
          avatar_frame?: string | null
          avatar_kind?: string
          bio?: string
          created_at?: string
          display_name?: string | null
          equipped_title?: string | null
          first_name?: string | null
          id?: string
          last_seen?: string
          photo_url?: string | null
          tg_id?: number
          updated_at?: string
          username?: string | null
        }
        Relationships: []
      }
      racing_tracks: {
        Row: {
          base_reward: number
          created_at: string
          difficulty: string
          distance_m: number
          duration_ms: number
          id: string
          is_active: boolean
          mode: string
          time_limit_ms: number | null
        }
        ComputedFields: never
        Insert: {
          base_reward?: number
          created_at?: string
          difficulty: string
          distance_m: number
          duration_ms: number
          id: string
          is_active?: boolean
          mode: string
          time_limit_ms?: number | null
        }
        Update: {
          base_reward?: number
          created_at?: string
          difficulty?: string
          distance_m?: number
          duration_ms?: number
          id?: string
          is_active?: boolean
          mode?: string
          time_limit_ms?: number | null
        }
        Relationships: []
      }
      rent_payments: {
        Row: {
          amount: number
          claimed_at: string | null
          created_at: string
          id: string
          source: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          claimed_at?: string | null
          created_at?: string
          id?: string
          source: string
          user_id: string
        }
        Update: {
          amount?: number
          claimed_at?: string | null
          created_at?: string
          id?: string
          source?: string
          user_id?: string
        }
        Relationships: []
      }
      transactions: {
        Row: {
          amount: number
          counts_as_earned: boolean
          created_at: string
          id: string
          kind: string
          ref: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          amount: number
          counts_as_earned?: boolean
          created_at?: string
          id?: string
          kind: string
          ref?: string | null
          user_id: string
        }
        Update: {
          amount?: number
          counts_as_earned?: boolean
          created_at?: string
          id?: string
          kind?: string
          ref?: string | null
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      abandon_race: { Args: { p_session_id: string }; Returns: Json }
      admin_adjust_balance: {
        Args: {
          p_admin_user: string
          p_amount: number
          p_reason: string
          p_request_id: string
          p_target_user: string
        }
        Returns: Json
      }
      admin_adjust_xp: {
        Args: {
          p_reason: string
          p_request_id: string
          p_target_user: string
          p_xp: number
        }
        Returns: Json
      }
      admin_anticheat_snapshot: {
        Args: { p_hours?: number; p_limit?: number }
        Returns: Json
      }
      admin_close_listing: {
        Args: { p_listing_id: string; p_reason: string }
        Returns: Json
      }
      admin_dashboard_snapshot_v2: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      admin_dashboard_stats:
        | { Args: Record<PropertyKey, never>; Returns: Json }
        | { Args: { p_admin_user: string }; Returns: Json }
      admin_get_catalog: { Args: { p_catalog: string }; Returns: Json }
      admin_get_config: { Args: Record<PropertyKey, never>; Returns: Json }
      admin_list_audit: {
        Args: { p_limit?: number; p_offset?: number }
        Returns: Json
      }
      admin_list_players: {
        Args: { p_limit?: number; p_offset?: number; p_query?: string }
        Returns: Json
      }
      admin_market_overview: { Args: { p_limit?: number }; Returns: Json }
      admin_object_list: { Args: Record<PropertyKey, never>; Returns: Json }
      admin_object_publish: {
        Args: {
          p_object_id: string
          p_object_type: string
          p_reason: string
          p_request_id: string
        }
        Returns: Json
      }
      admin_object_save_draft: {
        Args: {
          p_object_type: string
          p_payload: Json
          p_reason: string
          p_request_id: string
        }
        Returns: Json
      }
      admin_object_set_active: {
        Args: {
          p_active: boolean
          p_object_id: string
          p_object_type: string
          p_reason: string
          p_request_id: string
        }
        Returns: Json
      }
      admin_player_detail: { Args: { p_target_user: string }; Returns: Json }
      admin_racing_monitoring_snapshot: {
        Args: { p_hours?: number; p_limit?: number }
        Returns: Json
      }
      admin_revoke_ban: {
        Args: { p_reason: string; p_target_user: string }
        Returns: Json
      }
      admin_send_notification: {
        Args: {
          p_body: string
          p_kind: string
          p_target_user?: string
          p_title: string
        }
        Returns: Json
      }
      admin_set_ban: {
        Args: {
          p_banned_until?: string
          p_reason: string
          p_target_user: string
        }
        Returns: Json
      }
      admin_update_catalog: {
        Args: {
          p_catalog: string
          p_id: string
          p_reason: string
          p_request_id: string
          p_values: Json
        }
        Returns: Json
      }
      admin_update_config: {
        Args: {
          p_key: string
          p_reason: string
          p_request_id: string
          p_value: Json
        }
        Returns: Json
      }
      bump_talk: { Args: Record<PropertyKey, never>; Returns: undefined }
      buy_business: { Args: { p_business: string }; Returns: Json }
      buy_car: { Args: { p_model: string }; Returns: Json }
      buy_property: { Args: { p_id: string }; Returns: Json }
      buy_tool: { Args: { p_to: number; p_tool: string }; Returns: Json }
      car_deals: { Args: Record<PropertyKey, never>; Returns: Json }
      check_my_achievements: {
        Args: { p_timezone_offset?: number }
        Returns: Json
      }
      claim_daily: { Args: Record<PropertyKey, never>; Returns: Json }
      claim_rent: { Args: { p_id?: string }; Returns: Json }
      claim_task: { Args: { p_task: string }; Returns: Json }
      finish_minigame: {
        Args: { p_score: number; p_session_id: string }
        Returns: Json
      }
      finish_race: {
        Args: { p_actions: Json; p_session_id: string }
        Returns: Json
      }
      game_bootstrap: { Args: Record<PropertyKey, never>; Returns: Json }
      get_minigame_status: { Args: Record<PropertyKey, never>; Returns: Json }
      get_my_achievement_shelf: {
        Args: Record<PropertyKey, never>
        Returns: string[]
      }
      get_my_profile_visitors: {
        Args: { p_limit?: number }
        Returns: {
          avatar_data: string
          avatar_frame: string
          avatar_kind: string
          display_name: string
          first_name: string
          last_seen_at: string
          photo_url: string
          total_visits: number
          username: string
          visitor_id: string
        }[]
      }
      get_my_racing_stats: { Args: Record<PropertyKey, never>; Returns: Json }
      get_player_leaderboard: {
        Args: { p_limit?: number; p_metric?: string }
        Returns: {
          avatar_data: string
          avatar_frame: string
          avatar_kind: string
          display_name: string
          first_name: string
          metric_value: number
          photo_url: string
          place: number
          profile_id: string
          username: string
        }[]
      }
      get_profile_rating_summary: {
        Args: { p_profile_id?: string }
        Returns: {
          dislikes: number
          likes: number
          my_vote: number
        }[]
      }
      get_public_player_profile: {
        Args: { p_profile_id: string }
        Returns: {
          achievements_count: number
          avatar_data: string
          avatar_frame: string
          avatar_kind: string
          balance: number
          bio: string
          businesses_owned: number
          cars_owned: number
          completed_repairs: number
          completed_tasks: number
          display_name: string
          events_solved: number
          houses_owned: number
          lifetime_earned: number
          minigames_played: number
          photo_url: string
          profile_id: string
          xp: number
        }[]
      }
      get_public_player_racing_stats: {
        Args: { p_profile_id: string }
        Returns: Json
      }
      get_racing_leaderboard: {
        Args: { p_limit?: number; p_metric: string }
        Returns: Json
      }
      get_random_event: {
        Args: { p_weather?: string; p_winter?: boolean }
        Returns: Json
      }
      mark_notifications_read: {
        Args: Record<PropertyKey, never>
        Returns: undefined
      }
      market_buy_listing: { Args: { p_listing_id: string }; Returns: Json }
      market_cancel_listing: { Args: { p_listing_id: string }; Returns: Json }
      market_create_listing: {
        Args: { p_car_id: string; p_price: number }
        Returns: Json
      }
      market_listings: {
        Args: Record<PropertyKey, never>
        Returns: {
          car_class: string
          car_id: string
          car_name: string
          condition: number
          created_at: string
          hp: number
          listing_id: string
          model_id: string
          price: number
          seller_avatar_data: string
          seller_avatar_kind: string
          seller_id: string
          seller_name: string
        }[]
      }
      market_my_cars: {
        Args: Record<PropertyKey, never>
        Returns: {
          car_class: string
          car_id: string
          car_name: string
          condition: number
          garage_id: string
          hp: number
          model_id: string
          status: string
        }[]
      }
      market_my_listings: {
        Args: Record<PropertyKey, never>
        Returns: {
          car_class: string
          car_id: string
          car_name: string
          condition: number
          created_at: string
          hp: number
          listing_id: string
          model_id: string
          price: number
          status: string
        }[]
      }
      market_my_trades: {
        Args: Record<PropertyKey, never>
        Returns: {
          buyer_id: string
          car_id: string
          car_name: string
          commission: number
          created_at: string
          listing_id: string
          model_id: string
          price: number
          role: string
          seller_id: string
          seller_profit: number
          trade_id: string
        }[]
      }
      move_car: { Args: { p_car: string; p_garage: string }; Returns: Json }
      open_business: { Args: { p_biz: string }; Returns: Json }
      pause_race: { Args: { p_session_id: string }; Returns: Json }
      record_profile_visit: {
        Args: { p_profile_id: string }
        Returns: undefined
      }
      reset_my_game: { Args: Record<PropertyKey, never>; Returns: Json }
      resolve_random_event: {
        Args: { p_choice: number; p_event_id: string }
        Returns: Json
      }
      resume_race: { Args: { p_session_id: string }; Returns: Json }
      set_my_achievement_shelf: { Args: { p_ids: string[] }; Returns: string[] }
      set_my_title: { Args: { p_title: string }; Returns: string }
      set_profile_rating: {
        Args: { p_profile_id: string; p_value: number }
        Returns: {
          dislikes: number
          likes: number
          my_vote: number
        }[]
      }
      start_district: { Args: { p_obj: string }; Returns: Json }
      start_minigame: { Args: { p_game_id: string }; Returns: Json }
      start_race: {
        Args: { p_car_id: string; p_difficulty: string; p_mode: string }
        Returns: Json
      }
      start_work: { Args: { p_work: string }; Returns: Json }
      sync_my_game_stats: {
        Args: { p_balance: number; p_lifetime_earned: number; p_xp: number }
        Returns: undefined
      }
      trade_in: { Args: { p_car: string }; Returns: Json }
      update_my_profile: {
        Args: {
          p_avatar_data?: string
          p_avatar_frame?: string
          p_avatar_kind?: string
          p_bio?: string
          p_display_name?: string
        }
        Returns: undefined
      }
      upgrade_business: { Args: { p_biz: string; p_to: number }; Returns: Json }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
