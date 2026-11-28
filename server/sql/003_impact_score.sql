-- ============================================================================
-- 003 — keep impact_score live
-- ============================================================================
-- `recompute_impact_score()` existed in 001 but nothing ever called it, so
-- every profile showed 0 no matter how much engagement it had. A function
-- nobody invokes is not a feature.
--
-- The score is "chains received + likes received across all your Sparks".
-- Recomputing on every like/chain is a small aggregate over one creator's
-- rows, which is cheap and — unlike a stored counter — cannot drift.
--
-- It fires on UPDATE of the counters too, because like_count and chain_count
-- are themselves maintained by triggers, so the value is already correct by
-- the time this runs.
-- ============================================================================

create or replace function public.refresh_impact_score()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    perform public.recompute_impact_score(old.creator_id);
    return null;
  end if;

  perform public.recompute_impact_score(new.creator_id);

  -- A chain also credits the parent's creator, whose chain_count just moved.
  if new.parent_spark_id is not null then
    perform public.recompute_impact_score(
      (select creator_id from public.sparks where id = new.parent_spark_id)
    );
  end if;

  return null;
end;
$$;

drop trigger if exists after_spark_impact on public.sparks;
create trigger after_spark_impact
  after insert or update of like_count, chain_count or delete on public.sparks
  for each row execute function public.refresh_impact_score();

-- Backfill anyone who already has engagement.
do $$
declare
  r record;
begin
  for r in select id from public.profiles loop
    perform public.recompute_impact_score(r.id);
  end loop;
end $$;
