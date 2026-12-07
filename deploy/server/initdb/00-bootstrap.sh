#!/bin/sh
# Roles and schemas a hosted Supabase project already has. Runs once, on an empty volume.
set -e
psql -v ON_ERROR_STOP=1 -U postgres -d postgres <<SQL
create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;
create role authenticator login noinherit password '${AUTHENTICATOR_PASSWORD}';
grant anon, authenticated, service_role to authenticator;
create role supabase_auth_admin login noinherit createrole password '${AUTH_DB_PASSWORD}';
create schema auth authorization supabase_auth_admin;
alter role supabase_auth_admin set search_path = auth;
grant usage on schema auth to anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;
create schema devstack;
create table devstack.applied_migrations (version text primary key, applied_at timestamptz not null default now());
SQL
