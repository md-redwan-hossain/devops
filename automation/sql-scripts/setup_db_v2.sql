-- ============================================================================
-- setup_db_v2.sql — role-based ownership with three login users
-- ============================================================================
-- Only CREATE DATABASE / \c must stay outside plpgsql. Keep \set dbname in
-- sync with DECLARE dbname. Run e.g.: psql -d postgres -f setup_db_v2.sql
-- ============================================================================

\set dbname 'test_db'

SELECT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'dbname') AS db_exists
\gset
\if :db_exists
\else
    CREATE DATABASE :dbname;
\endif

\c :dbname

DO $$
DECLARE
  -- ===== NAMES / PASSWORDS =====
  dbname            text := 'test_db';
  owner_role        text := 'test_db_owner';
  rw_role           text := 'test_db_rw';
  ro_role           text := 'test_db_ro';
  owner_user        text := 'test_db_admin';
  owner_password    text := 'owner_password';
  regular_user      text := 'test_db_user';
  regular_password  text := 'regular_password';
  readonly_user     text := 'test_db_readonly';
  readonly_password text := 'readonly_password';

  -- ===== CONTROL FLAGS =====
  drop_existing        boolean := false;
  create_owner_user    boolean := true;
  create_regular_user  boolean := true;
  create_readonly_user boolean := true;

  s text;
BEGIN
  -- --------------------------------------------------------------------------
  -- DROP EXISTING (login users first, then group roles)
  -- --------------------------------------------------------------------------
  IF drop_existing THEN
    IF create_owner_user AND EXISTS (SELECT 1 FROM pg_roles WHERE rolname = owner_user) THEN
      EXECUTE format('DROP ROLE %I', owner_user);
    END IF;
    IF create_regular_user AND EXISTS (SELECT 1 FROM pg_roles WHERE rolname = regular_user) THEN
      EXECUTE format('DROP ROLE %I', regular_user);
    END IF;
    IF create_readonly_user AND EXISTS (SELECT 1 FROM pg_roles WHERE rolname = readonly_user) THEN
      EXECUTE format('DROP ROLE %I', readonly_user);
    END IF;

    -- Reassign DB ownership so the owner group role can be dropped
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = owner_role) THEN
      EXECUTE format('ALTER DATABASE %I OWNER TO %I', dbname, current_user);
      EXECUTE format('DROP ROLE %I', owner_role);
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = rw_role) THEN
      EXECUTE format('DROP ROLE %I', rw_role);
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = ro_role) THEN
      EXECUTE format('DROP ROLE %I', ro_role);
    END IF;
  END IF;

  -- --------------------------------------------------------------------------
  -- NOLOGIN GROUP ROLES
  -- --------------------------------------------------------------------------
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = owner_role) THEN
    EXECUTE format('CREATE ROLE %I NOLOGIN', owner_role);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = rw_role) THEN
    EXECUTE format('CREATE ROLE %I NOLOGIN', rw_role);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = ro_role) THEN
    EXECUTE format('CREATE ROLE %I NOLOGIN', ro_role);
  END IF;

  EXECUTE format('ALTER DATABASE %I OWNER TO %I', dbname, owner_role);

  -- --------------------------------------------------------------------------
  -- LOGIN USERS + MEMBERSHIP
  -- --------------------------------------------------------------------------
  IF create_owner_user THEN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = owner_user) THEN
      EXECUTE format('CREATE USER %I WITH ENCRYPTED PASSWORD %L', owner_user, owner_password);
    END IF;
    EXECUTE format('GRANT %I TO %I', owner_role, owner_user);
    EXECUTE format('ALTER ROLE %I SET ROLE %I', owner_user, owner_role);
  END IF;

  IF create_regular_user THEN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = regular_user) THEN
      EXECUTE format('CREATE USER %I WITH ENCRYPTED PASSWORD %L', regular_user, regular_password);
    END IF;
    EXECUTE format('GRANT %I TO %I', rw_role, regular_user);
  END IF;

  IF create_readonly_user THEN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = readonly_user) THEN
      EXECUTE format('CREATE USER %I WITH ENCRYPTED PASSWORD %L', readonly_user, readonly_password);
    END IF;
    EXECUTE format('GRANT %I TO %I', ro_role, readonly_user);
  END IF;

  -- --------------------------------------------------------------------------
  -- DATABASE CONNECT for rw / ro groups
  -- --------------------------------------------------------------------------
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO %I', dbname, rw_role);
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO %I', dbname, ro_role);

  -- --------------------------------------------------------------------------
  -- SCHEMA GRANTS + DEFAULT PRIVILEGES (every user schema)
  -- --------------------------------------------------------------------------
  FOR s IN
    SELECT nspname FROM pg_namespace
    WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
  LOOP
    -- regular (CRUD) via rw_role
    EXECUTE format('GRANT USAGE ON SCHEMA %I TO %I', s, rw_role);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA %I TO %I', s, rw_role);
    EXECUTE format('GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA %I TO %I', s, rw_role);
    EXECUTE format('GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA %I TO %I', s, rw_role);

    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO %I',
      owner_role, s, rw_role);
    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO %I',
      owner_role, s, rw_role);
    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT EXECUTE ON FUNCTIONS TO %I',
      owner_role, s, rw_role);

    -- readonly via ro_role
    EXECUTE format('GRANT USAGE ON SCHEMA %I TO %I', s, ro_role);
    EXECUTE format('GRANT SELECT ON ALL TABLES IN SCHEMA %I TO %I', s, ro_role);
    EXECUTE format('GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA %I TO %I', s, ro_role);
    EXECUTE format('GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA %I TO %I', s, ro_role);

    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT SELECT ON TABLES TO %I',
      owner_role, s, ro_role);
    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT USAGE, SELECT ON SEQUENCES TO %I',
      owner_role, s, ro_role);
    EXECUTE format(
      'ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA %I GRANT EXECUTE ON FUNCTIONS TO %I',
      owner_role, s, ro_role);
  END LOOP;
END $$;
