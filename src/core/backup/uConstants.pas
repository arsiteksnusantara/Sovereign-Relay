unit uConstants;

{$mode objfpc}{$H+}



interface

uses SysUtils,

const
  { =========================================================================
    APPLICATION METADATA
    ========================================================================= }
  APP_NAME                 = 'SOVEREIGN RELAY';
  APP_SUBTITLE             = 'GRAND COMMAND CONSOLE';
  APP_VERSION              = '0.1.0-MVP';
  APP_DEFAULT_WINDOW_TITLE = 'SOVEREIGN RELAY // GRAND COMMAND CONSOLE';

  { =========================================================================
    DIRECTORY & FILE PATHS (RELATIVE TO EXECUTABLE IN bin/)
    ========================================================================= }
  DIR_ASSET                = 'asset' + PathDelim;
  DIR_CONFIG               = 'asset' + PathDelim + 'config' + PathDelim;
  DIR_DATA                 = 'asset' + PathDelim + 'data' + PathDelim;
  DIR_AUDIO                = 'asset' + PathDelim + 'audio' + PathDelim;

  FILE_SETTINGS_INI        = 'settings.ini';
  FILE_THEME_JSON          = 'theme.json';
  FILE_FACTIONS_JSON       = 'factions.json';
  FILE_HULLS_JSON          = 'hulls.json';
  FILE_COMPONENTS_JSON     = 'components.json';
  FILE_DIRECTIVES_JSON     = 'directives.json';
  FILE_RESOLUTIONS_JSON    = 'resolutions.json';
  FILE_TECH_TREE_JSON      = 'tech_tree.json';
  FILE_SECTOR_INIT_JSON    = 'sector_init.json';

  FILE_SCHEMA_SQL          = 'schema.sql';
  FILE_DATABASE_DB         = 'sovereign_relay.db';

  { =========================================================================
    AUDIO ASSET FILENAMES
    ========================================================================= }
  AUDIO_AMBIENCE_CONSOLE   = 'ambience_console.wav';
  AUDIO_SFX_UI_CLICK       = 'sfx_ui_click.wav';
  AUDIO_SFX_DIRECTIVE      = 'sfx_directive_toggle.wav';
  AUDIO_SFX_RADAR_PING     = 'sfx_radar_ping.wav';
  AUDIO_SFX_RELAY_STATIC   = 'sfx_relay_static.wav';
  AUDIO_SFX_ALERT_CRITICAL = 'sfx_alert_critical.wav';
  AUDIO_SFX_TURN_EXECUTE   = 'sfx_turn_execute.wav';

  DEFAULT_AUDIO_SAMPLE_RATE = 44100;
  DEFAULT_MASTER_VOLUME     = 0.85;
  DEFAULT_AMBIENCE_VOLUME   = 0.45;
  DEFAULT_SFX_VOLUME        = 0.90;

  { =========================================================================
    DISPLAY & UI LAYOUT DEFAULTS
    ========================================================================= }
  DEFAULT_SCREEN_WIDTH     = 1600;
  DEFAULT_SCREEN_HEIGHT    = 900;
  MIN_SCREEN_WIDTH         = 1280;
  MIN_SCREEN_HEIGHT        = 720;
  DEFAULT_TARGET_FPS       = 60;

  UI_TOP_BAR_HEIGHT        = 64;
  UI_LEFT_PANEL_WIDTH      = 340;
  UI_RIGHT_PANEL_WIDTH     = 340;
  UI_OUTER_MARGIN          = 12;
  UI_PANEL_GAP             = 12;
  UI_PANEL_PADDING         = 12;
  UI_CARD_SPACING          = 8;
  UI_BUTTON_HEIGHT         = 38;
  UI_EXECUTE_BUTTON_HEIGHT = 54;
  UI_BRACKET_LENGTH        = 10;
  UI_BORDER_THICKNESS      = 1;
  UI_SCANLINE_ALPHA        = 14;

  { =========================================================================
    RADAR & SECTOR COORDINATE BOUNDS
    ========================================================================= }
  RADAR_WORLD_MIN_X        = -500.0;
  RADAR_WORLD_MAX_X        = 500.0;
  RADAR_WORLD_MIN_Y        = -400.0;
  RADAR_WORLD_MAX_Y        = 400.0;
  RADAR_ZOOM_DEFAULT       = 1.0;
  RADAR_ZOOM_MIN           = 0.65;
  RADAR_ZOOM_MAX           = 2.20;
  RADAR_ZOOM_STEP          = 0.10;
  RADAR_NODE_HIT_RADIUS    = 18.0;
  RADAR_FLEET_HIT_RADIUS   = 16.0;
  RADAR_SWEEP_SPEED_DEG    = 24.0;
  RADAR_BASE_COMM_RANGE_LY = 3.2;

  { =========================================================================
    CORE GAMEPLAY & TURN RULES
    ========================================================================= }
  DEFAULT_STARTING_TURN        = 1;
  DEFAULT_AUTOSAVE_INTERVAL    = 5;
  SENATE_SESSION_INTERVAL      = 10;
  SENATE_RESOLUTION_DURATION   = 20;

  { =========================================================================
    SUBSPACE LATENCY & RELAY NETWORK RULES
    ========================================================================= }
  LATENCY_CORE_WORLD           = 0;
  LATENCY_MIN_TURNS            = 0;
  LATENCY_MAX_TURNS            = 6;
  LATENCY_NEBULA_PENALTY       = 1;
  LATENCY_UNREACHABLE          = 99;

  RELAY_DEFAULT_RADIUS         = 160.0;
  RELAY_DEFAULT_REDUCTION      = 1;
  RELAY_BUILD_COST_ALLOY       = 150.0;
  RELAY_BUILD_COST_CREDITS     = 200.0;
  RELAY_DEFAULT_MAINTENANCE    = 15.0;
  RELAY_REPAIR_COST_ALLOY      = 40.0;
  RELAY_REPAIR_AMOUNT          = 35.0;
  RELAY_THRESHOLD_DEGRADED     = 75.0;
  RELAY_THRESHOLD_OFFLINE      = 25.0;
  RELAY_QUANTUM_LATENCY        = 0;

  { =========================================================================
    GOVERNANCE, LOYALTY & CORRUPTION RULES
    ========================================================================= }
  GOV_COMPETENCE_MIN           = 1;
  GOV_COMPETENCE_MAX           = 5;
  GOV_LOYALTY_MIN              = 0.0;
  GOV_LOYALTY_MAX              = 100.0;
  GOV_CORRUPTION_MIN           = 0.0;
  GOV_CORRUPTION_MAX           = 100.0;

  GOV_LOYALTY_STABLE_MIN       = 60.0;
  GOV_LOYALTY_UNREST_MAX       = 35.0;
  GOV_REBELLION_LOYALTY_LIMIT  = 25.0;
  GOV_REBELLION_MIN_LATENCY    = 2;
  GOV_LATENCY_CORRUPTION_RATE  = 1.25;
  GOV_CORRUPTION_TAX_PENALTY   = 0.005;
  GOV_COMPETENCE_OUTPUT_STEP   = 0.08;
  GOV_BASE_SALARY_CREDITS      = 20.0;
  GOV_EMPIRE_COUP_RATIO        = 0.50;

  { =========================================================================
    BLUEPRINT ENGINEERING & COMBAT CONSTANTS
    ========================================================================= }
  BP_MAX_GRID_COLS             = 11;
  BP_MAX_GRID_ROWS             = 13;
  BP_MIN_THRUST_MASS_RATIO     = 0.25;
  BP_BASE_SPEED_FACTOR         = 1.0;
  BP_OVERHEAT_ACC_PENALTY      = 0.30;
  BP_OVERHEAT_DMG_PENALTY      = 0.25;

  COMBAT_MAX_ROUNDS            = 20;
  COMBAT_MIN_HIT_CHANCE        = 0.10;
  COMBAT_MAX_HIT_CHANCE        = 0.98;
  COMBAT_PD_MITIGATION_SCALE   = 0.015;
  COMBAT_PD_MAX_MITIGATION     = 0.80;
  COMBAT_ORBITAL_DEF_REGEN     = 10.0;
  COMBAT_RELAY_RAID_DAMAGE     = 35.0;

  FLEET_BASE_TRANSIT_TURNS     = 1;
  ANOMALY_SURVEY_RESEARCH_GAIN = 120.0;
  ANOMALY_SURVEY_LEVERAGE_GAIN = 25;

  { =========================================================================
    SENATE, LEVERAGE & VICTORY THRESHOLDS
    ========================================================================= }
  LEVERAGE_COST_BLUEPRINT_LEAK = 40;
  LEVERAGE_COST_SIGNAL_SPOOF   = 35;
  LEVERAGE_COST_PROXY_FUNDING  = 60;
  LEVERAGE_PER_SENATE_VOTE     = 25;
  LEVERAGE_BASE_PER_TURN       = 5;

  VICTORY_SENATE_VOTE_RATIO    = 0.66;
  VICTORY_NETWORK_COVERAGE     = 0.75;

  { =========================================================================
    CANONICAL IDENTIFIERS & STATUS STRINGS (MATCHING JSON / SQLITE SCHEMA)
    ========================================================================= }
  FACTION_ID_PLAYER_DEFAULT    = 'terran_directorate';
  FACTION_ID_K7                = 'faction_k7';
  FACTION_ID_AURELIAN          = 'aurelian_syndicate';

  DIRECTIVE_ID_WAR             = 'dir_war_mobilization';
  DIRECTIVE_ID_SCIENCE         = 'dir_scientific_autonomy';
  DIRECTIVE_ID_FISCAL          = 'dir_fiscal_extraction';
  DIRECTIVE_ID_FORTIFICATION   = 'dir_fortification';

  HULL_ID_CORVETTE             = 'hull_corvette';
  HULL_ID_FRIGATE              = 'hull_frigate';
  HULL_ID_CRUISER              = 'hull_cruiser';
  HULL_ID_DREADNOUGHT          = 'hull_dreadnought';

  TECH_ID_QUANTUM_RELAY        = 'tech_quantum_relay';

  STATUS_GAME_ACTIVE           = 'ACTIVE';
  STATUS_GAME_VICTORY          = 'VICTORY';
  STATUS_GAME_DEFEAT           = 'DEFEAT';

  VICTORY_TYPE_NONE            = '';
  VICTORY_TYPE_HEGEMONY        = 'HEGEMONY';
  VICTORY_TYPE_SENATE          = 'SENATE_SUPREMACY';
  VICTORY_TYPE_NETWORK         = 'NETWORK_DOMINANCE';
  DEFEAT_TYPE_CORE_LOST        = 'FALL_OF_CORE';
  DEFEAT_TYPE_COUP             = 'INTERNAL_COUP';

  STATUS_RELAY_ACTIVE          = 'ACTIVE';
  STATUS_RELAY_DEGRADED        = 'DEGRADED';
  STATUS_RELAY_OFFLINE         = 'OFFLINE';

  SEVERITY_INFO                = 'INFO';
  SEVERITY_SUCCESS             = 'SUCCESS';
  SEVERITY_WARNING             = 'WARNING';
  SEVERITY_CRITICAL            = 'CRITICAL';

  CATEGORY_COMMAND             = 'COMMAND';
  CATEGORY_COMBAT              = 'COMBAT';
  CATEGORY_GOVERNANCE          = 'GOVERNANCE';
  CATEGORY_RELAY               = 'RELAY';
  CATEGORY_ECONOMY             = 'ECONOMY';
  CATEGORY_INTEL               = 'INTEL';
  CATEGORY_SENATE              = 'SENATE';

  TECH_STATUS_LOCKED           = 'LOCKED';
  TECH_STATUS_RESEARCHING      = 'RESEARCHING';
  TECH_STATUS_UNLOCKED         = 'UNLOCKED';

  RES_STATUS_UPCOMING          = 'UPCOMING';
  RES_STATUS_ACTIVE            = 'ACTIVE';
  RES_STATUS_PASSED            = 'PASSED';
  RES_STATUS_REJECTED          = 'REJECTED';
  RES_STATUS_EXPIRED           = 'EXPIRED';

  VOTE_CHOICE_FOR              = 'FOR';
  VOTE_CHOICE_AGAINST          = 'AGAINST';
  VOTE_CHOICE_ABSTAIN          = 'ABSTAIN';

  DIFFICULTY_STANDARD          = 'STANDARD';
  DIFFICULTY_HARD              = 'HARD';
  DIFFICULTY_CHANCELLOR        = 'CHANCELLOR';

implementation

end.

