class TodayInSettingsTimeZone < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL
      CREATE OR REPLACE FUNCTION leihs_today()
      RETURNS date LANGUAGE sql STABLE AS $$
        SELECT (now() AT TIME ZONE COALESCE(
          (SELECT time_zone FROM public.settings WHERE id = 0), 'UTC'))::date
      $$;
    SQL

    # leihs_today() in a sub-select is evaluated once per query
    execute <<~SQL
      CREATE OR REPLACE VIEW public.unified_customer_orders AS
       SELECT public.uuid_generate_v5(public.uuid_ns_dns(), ('customer_order_'::text || (cs.id)::text)) AS id,
          cs.user_id,
          cs.purpose,
          ARRAY['APPROVED'::text] AS state,
          upper(cs.state) AS rental_state,
          (cs.created_at)::date AS from_date,
          max(COALESCE(rs.returned_date, rs.end_date)) AS until_date,
          ARRAY[cs.inventory_pool_id] AS inventory_pool_ids,
          ((((((((((((((((((((((((COALESCE(cs.purpose, ''::text) || ' '::text) || COALESCE(cs.note, ''::text)) || ' '::text) || COALESCE(cs.compact_id, ''::text)) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((os.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(os.product, ''::character varying))::text || ' '::text) || (COALESCE(os.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(os.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(os.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          false AS with_pickups,
          (cs.state = 'open'::text) AS with_returns,
          cs.created_at,
          cs.updated_at,
          NULL::text AS title,
          false AS lending_terms_accepted,
          NULL::text AS contact_details,
          array_agg(rs.id) AS reservation_ids,
          array_agg(DISTINCT rs.status) AS reservation_states,
          'contracts'::text AS origin_table
         FROM ((((public.contracts cs
           JOIN public.reservations rs ON ((rs.contract_id = cs.id)))
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.options os ON ((rs.option_id = os.id)))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
        GROUP BY cs.id
       HAVING (array_agg(DISTINCT rs.order_id) = ARRAY[NULL::uuid])
      UNION
       SELECT public.uuid_generate_v5(public.uuid_ns_dns(), ((('customer_order_'::text || (rs.user_id)::text) || '_'::text) || (rs.inventory_pool_id)::text)) AS id,
          rs.user_id,
          NULL::text AS purpose,
          ARRAY['APPROVED'::text] AS state,
              CASE
                  WHEN ((SELECT public.leihs_today()) > ALL (array_agg(rs.end_date))) THEN 'CLOSED'::text
                  ELSE 'OPEN'::text
              END AS rental_state,
          min(rs.start_date) AS from_date,
          max(rs.end_date) AS until_date,
          array_agg(DISTINCT rs.inventory_pool_id) AS inventory_pool_ids,
          ((((((((((((((((((string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((os.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(os.product, ''::character varying))::text || ' '::text) || (COALESCE(os.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(os.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(os.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          true AS with_pickups,
          false AS with_returns,
          min(rs.created_at) AS created_at,
          max(rs.updated_at) AS updated_at,
          NULL::text AS title,
          false AS lending_terms_accepted,
          NULL::text AS contact_details,
          array_agg(rs.id) AS reservation_ids,
          ARRAY['approved'::text] AS reservation_states,
          'reservations'::text AS origin_table
         FROM (((public.reservations rs
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
           LEFT JOIN public.options os ON ((rs.option_id = os.id)))
        WHERE ((rs.order_id IS NULL) AND (rs.contract_id IS NULL) AND (rs.status = 'approved'::text))
        GROUP BY rs.user_id, rs.inventory_pool_id
      UNION
       SELECT co.id,
          co.user_id,
          co.purpose,
          array_agg(DISTINCT upper(os.state)) AS state,
              CASE
                  WHEN every((((rs.status = 'submitted'::text) AND ((SELECT public.leihs_today()) > rs.end_date)) OR ((rs.status = 'approved'::text) AND ((SELECT public.leihs_today()) > rs.end_date)) OR (rs.status = ANY (ARRAY['closed'::text, 'rejected'::text, 'canceled'::text])))) THEN 'CLOSED'::text
                  ELSE 'OPEN'::text
              END AS rental_state,
          min(COALESCE((cs.created_at)::date, rs.start_date)) AS from_date,
          max(COALESCE(rs.returned_date, rs.end_date)) AS until_date,
          array_agg(DISTINCT os.inventory_pool_id) AS inventory_pool_ids,
          ((((((((((((((((((((((((((((COALESCE(co.purpose, ''::text) || ' '::text) || COALESCE(co.title, ''::text)) || ' '::text) || string_agg(COALESCE(cs.purpose, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE(cs.note, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE(cs.compact_id, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((ops.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ops.product, ''::character varying))::text || ' '::text) || (COALESCE(ops.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ops.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(ops.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          ('approved'::text = ANY (array_agg(rs.status))) AS with_pickups,
          ('signed'::text = ANY (array_agg(rs.status))) AS with_returns,
          co.created_at,
          co.updated_at,
          co.title,
          co.lending_terms_accepted,
          co.contact_details,
          array_agg(DISTINCT rs.id) AS reservation_ids,
          array_agg(DISTINCT rs.status) AS reservation_states,
          'customer_orders'::text AS origin_table
         FROM (((((((public.customer_orders co
           JOIN public.orders os ON ((os.customer_order_id = co.id)))
           LEFT JOIN public.reservations rs1 ON ((rs1.order_id = os.id)))
           LEFT JOIN public.reservations rs ON (((rs.id = rs1.id) OR ((rs.contract_id = rs1.contract_id) AND (rs.order_id IS NULL)))))
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.options ops ON (((rs.option_id = ops.id) AND (rs.order_id IS NULL))))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
           LEFT JOIN public.contracts cs ON ((rs.contract_id = cs.id)))
        GROUP BY co.id;
    SQL
  end

  def down
    execute <<~SQL
      CREATE OR REPLACE VIEW public.unified_customer_orders AS
       SELECT public.uuid_generate_v5(public.uuid_ns_dns(), ('customer_order_'::text || (cs.id)::text)) AS id,
          cs.user_id,
          cs.purpose,
          ARRAY['APPROVED'::text] AS state,
          upper(cs.state) AS rental_state,
          (cs.created_at)::date AS from_date,
          max(COALESCE(rs.returned_date, rs.end_date)) AS until_date,
          ARRAY[cs.inventory_pool_id] AS inventory_pool_ids,
          ((((((((((((((((((((((((COALESCE(cs.purpose, ''::text) || ' '::text) || COALESCE(cs.note, ''::text)) || ' '::text) || COALESCE(cs.compact_id, ''::text)) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((os.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(os.product, ''::character varying))::text || ' '::text) || (COALESCE(os.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(os.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(os.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          false AS with_pickups,
          (cs.state = 'open'::text) AS with_returns,
          cs.created_at,
          cs.updated_at,
          NULL::text AS title,
          false AS lending_terms_accepted,
          NULL::text AS contact_details,
          array_agg(rs.id) AS reservation_ids,
          array_agg(DISTINCT rs.status) AS reservation_states,
          'contracts'::text AS origin_table
         FROM ((((public.contracts cs
           JOIN public.reservations rs ON ((rs.contract_id = cs.id)))
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.options os ON ((rs.option_id = os.id)))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
        GROUP BY cs.id
       HAVING (array_agg(DISTINCT rs.order_id) = ARRAY[NULL::uuid])
      UNION
       SELECT public.uuid_generate_v5(public.uuid_ns_dns(), ((('customer_order_'::text || (rs.user_id)::text) || '_'::text) || (rs.inventory_pool_id)::text)) AS id,
          rs.user_id,
          NULL::text AS purpose,
          ARRAY['APPROVED'::text] AS state,
              CASE
                  WHEN (CURRENT_DATE > ALL (array_agg(rs.end_date))) THEN 'CLOSED'::text
                  ELSE 'OPEN'::text
              END AS rental_state,
          min(rs.start_date) AS from_date,
          max(rs.end_date) AS until_date,
          array_agg(DISTINCT rs.inventory_pool_id) AS inventory_pool_ids,
          ((((((((((((((((((string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((os.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(os.product, ''::character varying))::text || ' '::text) || (COALESCE(os.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(os.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(os.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          true AS with_pickups,
          false AS with_returns,
          min(rs.created_at) AS created_at,
          max(rs.updated_at) AS updated_at,
          NULL::text AS title,
          false AS lending_terms_accepted,
          NULL::text AS contact_details,
          array_agg(rs.id) AS reservation_ids,
          ARRAY['approved'::text] AS reservation_states,
          'reservations'::text AS origin_table
         FROM (((public.reservations rs
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
           LEFT JOIN public.options os ON ((rs.option_id = os.id)))
        WHERE ((rs.order_id IS NULL) AND (rs.contract_id IS NULL) AND (rs.status = 'approved'::text))
        GROUP BY rs.user_id, rs.inventory_pool_id
      UNION
       SELECT co.id,
          co.user_id,
          co.purpose,
          array_agg(DISTINCT upper(os.state)) AS state,
              CASE
                  WHEN every((((rs.status = 'submitted'::text) AND (CURRENT_DATE > rs.end_date)) OR ((rs.status = 'approved'::text) AND (CURRENT_DATE > rs.end_date)) OR (rs.status = ANY (ARRAY['closed'::text, 'rejected'::text, 'canceled'::text])))) THEN 'CLOSED'::text
                  ELSE 'OPEN'::text
              END AS rental_state,
          min(COALESCE((cs.created_at)::date, rs.start_date)) AS from_date,
          max(COALESCE(rs.returned_date, rs.end_date)) AS until_date,
          array_agg(DISTINCT os.inventory_pool_id) AS inventory_pool_ids,
          ((((((((((((((((((((((((((((COALESCE(co.purpose, ''::text) || ' '::text) || COALESCE(co.title, ''::text)) || ' '::text) || string_agg(COALESCE(cs.purpose, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE(cs.note, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE(cs.compact_id, ''::text), ' '::text)) || ' '::text) || string_agg(COALESCE((ms.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ms.product, ''::character varying))::text || ' '::text) || (COALESCE(ms.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ms.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE((ops.id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((((COALESCE(ops.product, ''::character varying))::text || ' '::text) || (COALESCE(ops.version, ''::character varying))::text), ' '::text)) || ' '::text) || string_agg((COALESCE(ops.manufacturer, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE(ops.inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg(COALESCE(("is".id)::text, ''::text), ' '::text)) || ' '::text) || string_agg((COALESCE("is".inventory_code, ''::character varying))::text, ' '::text)) || ' '::text) || string_agg((COALESCE("is".serial_number, ''::character varying))::text, ' '::text)) AS searchable,
          ('approved'::text = ANY (array_agg(rs.status))) AS with_pickups,
          ('signed'::text = ANY (array_agg(rs.status))) AS with_returns,
          co.created_at,
          co.updated_at,
          co.title,
          co.lending_terms_accepted,
          co.contact_details,
          array_agg(DISTINCT rs.id) AS reservation_ids,
          array_agg(DISTINCT rs.status) AS reservation_states,
          'customer_orders'::text AS origin_table
         FROM (((((((public.customer_orders co
           JOIN public.orders os ON ((os.customer_order_id = co.id)))
           LEFT JOIN public.reservations rs1 ON ((rs1.order_id = os.id)))
           LEFT JOIN public.reservations rs ON (((rs.id = rs1.id) OR ((rs.contract_id = rs1.contract_id) AND (rs.order_id IS NULL)))))
           LEFT JOIN public.models ms ON ((rs.model_id = ms.id)))
           LEFT JOIN public.options ops ON (((rs.option_id = ops.id) AND (rs.order_id IS NULL))))
           LEFT JOIN public.items "is" ON ((rs.item_id = "is".id)))
           LEFT JOIN public.contracts cs ON ((rs.contract_id = cs.id)))
        GROUP BY co.id;
    SQL

    execute "DROP FUNCTION leihs_today()"
  end
end
