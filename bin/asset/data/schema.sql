PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS game_state (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    sector_name TEXT NOT NULL,
    current_turn INTEGER NOT NULL DEFAULT 1,
    next_senate_turn INTEGER NOT NULL DEFAULT 10,
    active_resolution_id TEXT,
    player_faction_id TEXT NOT NULL,
    difficulty TEXT NOT NULL DEFAULT 'STANDARD',
    game_status TEXT NOT NULL DEFAULT 'ACTIVE',
    victory_type TEXT NOT NULL DEFAULT '',
    winner_faction_id TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS factions (
    id TEXT PRIMARY KEY,
    code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    short_name TEXT NOT NULL,
    is_player INTEGER NOT NULL DEFAULT 0,
    color_primary TEXT NOT NULL,
    color_secondary TEXT NOT NULL,
    ideology TEXT NOT NULL,
    personality TEXT NOT NULL,
    leader_title TEXT NOT NULL,
    leader_name TEXT NOT NULL,
    core_world_name TEXT NOT NULL,
    credits REAL NOT NULL DEFAULT 0.0,
    alloy REAL NOT NULL DEFAULT 0.0,
    research REAL NOT NULL DEFAULT 0.0,
    command_capacity INTEGER NOT NULL DEFAULT 10,
    command_used INTEGER NOT NULL DEFAULT 0,
    leverage INTEGER NOT NULL DEFAULT 0,
    senate_votes INTEGER NOT NULL DEFAULT 1,
    active_tech_id TEXT NOT NULL DEFAULT '',
    is_eliminated INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS faction_techs (
    faction_id TEXT NOT NULL,
    tech_id TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'LOCKED',
    progress_points REAL NOT NULL DEFAULT 0.0,
    unlocked_turn INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (faction_id, tech_id),
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS star_systems (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    star_class TEXT NOT NULL,
    planet_class TEXT NOT NULL,
    x REAL NOT NULL,
    y REAL NOT NULL,
    owner_faction_id TEXT NOT NULL DEFAULT '',
    is_core_world INTEGER NOT NULL DEFAULT 0,
    population_billions REAL NOT NULL DEFAULT 0.0,
    base_credits REAL NOT NULL DEFAULT 0.0,
    base_alloy REAL NOT NULL DEFAULT 0.0,
    base_research REAL NOT NULL DEFAULT 0.0,
    orbital_defense REAL NOT NULL DEFAULT 0.0,
    has_anomaly INTEGER NOT NULL DEFAULT 0,
    anomaly_type TEXT NOT NULL DEFAULT '',
    anomaly_surveyed INTEGER NOT NULL DEFAULT 0,
    has_nebula INTEGER NOT NULL DEFAULT 0,
    active_directive_id TEXT NOT NULL DEFAULT '',
    governor_id TEXT NOT NULL DEFAULT '',
    computed_latency INTEGER NOT NULL DEFAULT 0,
    is_explored_by_player INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS subspace_lanes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    from_system_id TEXT NOT NULL,
    to_system_id TEXT NOT NULL,
    latency_weight INTEGER NOT NULL DEFAULT 1,
    is_disrupted INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (from_system_id) REFERENCES star_systems(id) ON DELETE CASCADE,
    FOREIGN KEY (to_system_id) REFERENCES star_systems(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS relay_nodes (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    owner_faction_id TEXT NOT NULL,
    system_id TEXT NOT NULL,
    x REAL NOT NULL,
    y REAL NOT NULL,
    signal_radius REAL NOT NULL DEFAULT 150.0,
    latency_reduction INTEGER NOT NULL DEFAULT 1,
    integrity REAL NOT NULL DEFAULT 100.0,
    status TEXT NOT NULL DEFAULT 'ACTIVE',
    maintenance_credits REAL NOT NULL DEFAULT 15.0,
    FOREIGN KEY (owner_faction_id) REFERENCES factions(id) ON DELETE CASCADE,
    FOREIGN KEY (system_id) REFERENCES star_systems(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS governors (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    faction_id TEXT NOT NULL,
    assigned_system_id TEXT NOT NULL DEFAULT '',
    competence INTEGER NOT NULL DEFAULT 3,
    ideology TEXT NOT NULL,
    loyalty REAL NOT NULL DEFAULT 75.0,
    corruption REAL NOT NULL DEFAULT 10.0,
    is_rebellious INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS ship_blueprints (
    id TEXT PRIMARY KEY,
    faction_id TEXT NOT NULL,
    name TEXT NOT NULL,
    hull_id TEXT NOT NULL,
    is_active INTEGER NOT NULL DEFAULT 1,
    cost_alloy REAL NOT NULL DEFAULT 0.0,
    cost_credits REAL NOT NULL DEFAULT 0.0,
    maintenance_credits REAL NOT NULL DEFAULT 0.0,
    command_cost INTEGER NOT NULL DEFAULT 1,
    build_turns INTEGER NOT NULL DEFAULT 2,
    hull_hp REAL NOT NULL DEFAULT 100.0,
    armor_hp REAL NOT NULL DEFAULT 0.0,
    shield_hp REAL NOT NULL DEFAULT 0.0,
    shield_regen REAL NOT NULL DEFAULT 0.0,
    pd_rating REAL NOT NULL DEFAULT 0.0,
    power_output INTEGER NOT NULL DEFAULT 0,
    power_draw INTEGER NOT NULL DEFAULT 0,
    thermal_load INTEGER NOT NULL DEFAULT 0,
    thermal_cap INTEGER NOT NULL DEFAULT 0,
    total_mass REAL NOT NULL DEFAULT 0.0,
    total_thrust REAL NOT NULL DEFAULT 0.0,
    evasion REAL NOT NULL DEFAULT 0.0,
    sensor_range INTEGER NOT NULL DEFAULT 2,
    latency_reduction INTEGER NOT NULL DEFAULT 0,
    modules_json TEXT NOT NULL DEFAULT '[]',
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS fleets (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    owner_faction_id TEXT NOT NULL,
    current_system_id TEXT NOT NULL,
    target_system_id TEXT NOT NULL DEFAULT '',
    eta_turns INTEGER NOT NULL DEFAULT 0,
    doctrine TEXT NOT NULL DEFAULT 'DefensiveScreen',
    pending_target_system_id TEXT NOT NULL DEFAULT '',
    order_latency_remaining INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (owner_faction_id) REFERENCES factions(id) ON DELETE CASCADE,
    FOREIGN KEY (current_system_id) REFERENCES star_systems(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS fleet_ships (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    fleet_id TEXT NOT NULL,
    blueprint_id TEXT NOT NULL,
    ship_count INTEGER NOT NULL DEFAULT 1,
    current_hp REAL NOT NULL DEFAULT 100.0,
    current_shield REAL NOT NULL DEFAULT 0.0,
    FOREIGN KEY (fleet_id) REFERENCES fleets(id) ON DELETE CASCADE,
    FOREIGN KEY (blueprint_id) REFERENCES ship_blueprints(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS shipyard_queue (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    faction_id TEXT NOT NULL,
    system_id TEXT NOT NULL,
    blueprint_id TEXT NOT NULL,
    target_fleet_id TEXT NOT NULL DEFAULT '',
    turns_remaining INTEGER NOT NULL DEFAULT 2,
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE,
    FOREIGN KEY (system_id) REFERENCES star_systems(id) ON DELETE CASCADE,
    FOREIGN KEY (blueprint_id) REFERENCES ship_blueprints(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS telemetry_reports (
    id TEXT PRIMARY KEY,
    faction_id TEXT NOT NULL,
    severity TEXT NOT NULL DEFAULT 'INFO',
    category TEXT NOT NULL DEFAULT 'COMMAND',
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    system_id TEXT NOT NULL DEFAULT '',
    turn_occurred INTEGER NOT NULL,
    turn_arrival INTEGER NOT NULL,
    is_read INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS senate_resolutions (
    id TEXT PRIMARY KEY,
    code TEXT NOT NULL,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    category TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'UPCOMING',
    proposed_turn INTEGER NOT NULL DEFAULT 0,
    enacted_turn INTEGER NOT NULL DEFAULT 0,
    expires_turn INTEGER NOT NULL DEFAULT 0,
    votes_for INTEGER NOT NULL DEFAULT 0,
    votes_against INTEGER NOT NULL DEFAULT 0,
    effect_json TEXT NOT NULL DEFAULT '{}'
);

CREATE TABLE IF NOT EXISTS senate_votes (
    resolution_id TEXT NOT NULL,
    faction_id TEXT NOT NULL,
    vote_choice TEXT NOT NULL DEFAULT 'ABSTAIN',
    leverage_committed INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (resolution_id, faction_id),
    FOREIGN KEY (resolution_id) REFERENCES senate_resolutions(id) ON DELETE CASCADE,
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS turn_history (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    turn_number INTEGER NOT NULL,
    faction_id TEXT NOT NULL,
    credits REAL NOT NULL DEFAULT 0.0,
    alloy REAL NOT NULL DEFAULT 0.0,
    research REAL NOT NULL DEFAULT 0.0,
    leverage INTEGER NOT NULL DEFAULT 0,
    systems_owned INTEGER NOT NULL DEFAULT 0,
    fleet_power REAL NOT NULL DEFAULT 0.0,
    FOREIGN KEY (faction_id) REFERENCES factions(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_star_systems_owner ON star_systems(owner_faction_id);
CREATE INDEX IF NOT EXISTS idx_relay_nodes_owner ON relay_nodes(owner_faction_id);
CREATE INDEX IF NOT EXISTS idx_fleets_owner ON fleets(owner_faction_id);
CREATE INDEX IF NOT EXISTS idx_telemetry_arrival ON telemetry_reports(faction_id, turn_arrival, is_archived);
CREATE INDEX IF NOT EXISTS idx_turn_history_lookup ON turn_history(faction_id, turn_number);

