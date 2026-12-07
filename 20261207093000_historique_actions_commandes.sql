-- Journaliser les transitions normales, individuelles ou groupées, dans la
-- même transaction que l'UPDATE. Les refus et annulations gardent leur
-- mécanisme existant. Un retour administratif en arrière n'est pas une
-- nouvelle arrivée de colis.
begin;

create or replace function public.historique_actions_commandes()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $$
declare
  v_action text;
  v_details text;
begin
  if old.statut = 'en_attente' and new.statut = 'validee' then
    v_action := 'Commande validée';
  elsif old.statut = 'validee' and new.statut = 'commandee' then
    v_action := 'Commande passée';
    if new.prix_reel is not null then
      v_details := 'Prix réel : ' || new.prix_reel::text || ' €';
    end if;
  elsif old.statut = 'commandee' and new.statut = 'colis_arrive' then
    v_action := 'Colis arrivé';
  elsif old.statut = 'colis_arrive' and new.statut = 'receptionnee' then
    v_action := 'Commande réceptionnée par le groupe';
  else
    return new;
  end if;

  -- auth.uid() correspond au compte qui effectue l'action, et non au groupe.
  -- Depuis le SQL Editor sans session utilisateur, user_id reste NULL.
  insert into public.historique_commandes (commande_id, user_id, action, details)
  values (new.id, auth.uid(), v_action, v_details);
  return new;
end;
$$;

revoke all on function public.historique_actions_commandes() from public, anon, authenticated;

drop trigger if exists historique_actions_commandes_trigger on public.commandes;
create trigger historique_actions_commandes_trigger
after update of statut on public.commandes
for each row
when (old.statut is distinct from new.statut)
execute function public.historique_actions_commandes();

commit;
