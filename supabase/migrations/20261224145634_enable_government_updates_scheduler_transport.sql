-- Keep pg_net objects out of the exposed public schema.
create schema if not exists extensions;
create extension if not exists pg_net with schema extensions;
