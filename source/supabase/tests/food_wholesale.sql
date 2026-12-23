-- ============================================================================
--  اختبار الجملة والتجزئة للمواد الغذائية (patch_38 → patch_42)
--  على قاعدة جديدة: psql -f food_wholesale.sql ← كل سطر يجب أن يبدأ بـ ok
-- ============================================================================
\set QUIET 1
\pset tuples_only on
\pset format unaligned
\set ON_ERROR_STOP 1
begin;
insert into branches (code, name, type) values ('B1','فرع 1','branch');
create temp table u(n int, role text, br text);
insert into u values (1,'super_admin','MAIN'),(2,'head_office','MAIN'),(3,'accountant','MAIN'),(4,'warehouse_manager','MAIN'),(5,'branch_manager','B1'),(6,'sales_staff','B1'),(7,'sales_rep','B1'),(8,'sales_rep','B1');
insert into auth.users (id) select ('0000000'||n||'-0000-0000-0000-000000000000')::uuid from u;
insert into auth.users (id) values ('00000009-0000-0000-0000-000000000000');   -- حساب بلا ملف مستخدم
insert into employees (full_name, branch_id, commission_rate) select 'e'||n, (select id from branches where code = br), 2 from u;
insert into profiles (id, branch_id, role_id, username, full_name, employee_id)
  select ('0000000'||n||'-0000-0000-0000-000000000000')::uuid, e.branch_id, (select id from roles where code = u.role), 'u'||n, 'u'||n, e.id from u join employees e on e.full_name = 'e'||n;
insert into suppliers (name) values ('مورد أرز');
create or replace function pg_temp.as_(n int) returns void language sql as $$ select set_config('request.jwt.claim.sub', '0000000'||n||'-0000-0000-0000-000000000000', false) $$;
create or replace function pg_temp.try(q text) returns text language plpgsql as $$ declare v text; begin execute q into v; return coalesce(v,'(null)'); exception when others then return 'ERR '||sqlerrm; end $$;
create or replace function pg_temp.eq(l text, a text, b text) returns text language sql as $$ select case when a = b then 'ok   ' else 'FAIL ' end || l || case when a = b then '' else ' → got ['||coalesce(a,'null')||'] want ['||b||']' end $$;
create or replace function pg_temp.er(l text, q text, e text) returns text language plpgsql as $$ declare v text := pg_temp.try(q); begin return case when v like 'ERR '||e||'%' then 'ok   ' else 'FAIL ' end || l || case when v like 'ERR '||e||'%' then '' else ' → got ['||v||']' end; end $$;
create temp table k(n text primary key, v text); grant all on k to authenticated;
create or replace function pg_temp.g(a text) returns text language sql as $$ select v from k where n = a $$;
create or replace function pg_temp.s(a text, b text) returns text language sql as $$ insert into k values (a, b) on conflict (n) do update set v = excluded.v returning v $$;
grant execute on all functions in schema pg_temp to authenticated;
insert into k select 'B1', id::text from branches where code='B1'; insert into k select 'MAIN', id::text from branches where code='MAIN';
insert into k select 'cash', id::text from payment_methods where type='cash' limit 1; insert into k select 'sup', id::text from suppliers limit 1;
set role authenticated;

\echo '── الأمان'
select pg_temp.as_(9);
select pg_temp.eq('حساب بلا ملف لا يقرأ المنتجات والإعدادات', (select count(*)::text from settings)||'/'||(select count(*) from accounts), '0/0');
select pg_temp.as_(2);
select pg_temp.er('الإدارة لا ترقّي نفسها', $q$update profiles set role_id = (select id from roles where code='super_admin') where id = auth.uid()$q$, 'CANNOT_EDIT_SELF');
select pg_temp.er('الإدارة لا ترقّي غيرها لمدير نظام', $q$update profiles set role_id = (select id from roles where code='super_admin') where username='u6'$q$, 'SUPER_ADMIN_LOCKED');
select pg_temp.er('الإدارة لا توقف مدير النظام', $q$update profiles set is_active = false where username='u1'$q$, 'SUPER_ADMIN_LOCKED');
select pg_temp.eq('الإدارة تعدّل مستخدماً عادياً', pg_temp.try($q$update profiles set full_name='u6x' where username='u6' returning full_name$q$), 'u6x');
select pg_temp.er('الإدارة لا تطبّق القالب', $q$select fn_apply_activity('food')$q$, 'FORBIDDEN');
select pg_temp.eq('حفظ بيانات الشركة', pg_temp.try($q$update company_profile set mobile='99', commercial_register='1', return_policy_text='x' returning mobile$q$), '99');
select pg_temp.eq('ملاحظة جديدة', pg_temp.try($q$insert into manager_notes(title) values ('a') returning title$q$), 'a');
select pg_temp.eq('لون المخزون', pg_temp.try($q$select fn_inventory_color_rule_set(null, 5, 20)::text$q$), '');
select pg_temp.eq('إجراءاتي السريعة', pg_temp.try($q$select fn_set_my_dashboard_actions('["/pos"]')::text$q$), '');

\echo '── القالب'
select pg_temp.as_(1);
select pg_temp.eq('تطبيق قالب الغذائية', pg_temp.try($q$select fn_apply_activity('food')->>'categories'$q$), '11');
select pg_temp.eq('الهدايا موقوفة من الخادم', has_permission('gifts','view')::text, 'false');
select pg_temp.eq('المبيعات تعمل', has_permission('sales','view')::text, 'true');

\echo '── الاستيراد'
select pg_temp.eq('فحص يكشف الخطأ ولا يكتب', pg_temp.try($q$select (r->>'ok')||(r->'errors'->0->>'row')||(select count(*) from products) from fn_import_products('[{"name":"أ","retail_price":"1"},{"name":"","retail_price":"1"}]', false) r$q$), 'false20');
select pg_temp.eq('استيراد فعلي', pg_temp.try($q$select (r->>'ok')||(r->>'created')||(r->>'opening') from fn_import_products('[
 {"name":"أرز 1ك","sku":"R1","barcode":"1001","category":"أرز وحبوب","cost_price":"0.800","retail_price":"1.050","wholesale_price":"0.950","min_price":"0.900","min_stock":"50","max_stock":"240","supplier":"مورد أرز","tax_rate":"0","unit2_name":"كرتون","unit2_factor":"24","unit2_barcode":"2001","unit2_retail":"24","unit2_wholesale":"22.5","opening_qty":"480"},
 {"name":"حليب","sku":"M1","barcode":"1002","cost_price":"0.200","retail_price":"0.300","wholesale_price":"0.250","tax_rate":"5","track_expiry":true,"unit2_name":"شدة","unit2_factor":"7","unit2_wholesale":"1.700","opening_qty":"70","expiry_date":"2020-01-01"}]', false, (select v::uuid from k where n='B1')) r$q$), 'true22');
insert into k select 'rice', id::text from products where sku='R1'; insert into k select 'milk', id::text from products where sku='M1';
insert into k select 'ctn', id::text from product_units where barcode='2001'; insert into k select 'pack', id::text from product_units where name='شدة';
select pg_temp.eq('إعادة الاستيراد تحدّث ولا تكرر', pg_temp.try($q$select (r->>'created')||(r->>'updated') from fn_import_products('[{"name":"أرز 1ك","sku":"R1","retail_price":"1.100"}]', false) r$q$), '01');
select pg_temp.eq('الخلية الفارغة لا تمسح', (select min_price||'/'||retail_price from products where sku='R1'), '0.900/1.100');
select pg_temp.er('باركود مكرر مرفوض', format($q$select fn_save_product_units(%L, '[{"name":"x","factor":2,"barcode":"1001"}]')$q$, pg_temp.g('milk')), 'BARCODE_EXISTS');

\echo '── الأسعار'
insert into price_lists (name, base, adjust_percent) values ('مطاعم','wholesale',-10);
insert into price_list_items (price_list_id, product_id, product_unit_id, min_qty, price) select id, pg_temp.g('rice')::uuid, pg_temp.g('ctn')::uuid, 10, 21 from price_lists;
insert into customers (name, phone, customer_type, payment_terms_days) values ('جملة','90001','wholesale',30);
insert into customers (name, phone, customer_type, price_list_id) select 'مطعم','90002','wholesale', id from price_lists;
insert into customers (name, phone) values ('مفرق','90003');
insert into k select 'cw', id::text from customers where phone='90001'; insert into k select 'cr', id::text from customers where phone='90002'; insert into k select 'cc', id::text from customers where phone='90003';
create or replace function pg_temp.pr(c text, un text, q numeric) returns text language sql as $$ select trim_scale(price)::text from fn_sell_prices(jsonb_build_array(jsonb_build_object('product_id', pg_temp.g('rice'), 'product_unit_id', pg_temp.g(un), 'qty', q)), pg_temp.g(c)::uuid, pg_temp.g('B1')::uuid) $$;
grant execute on function pg_temp.pr(text,text,numeric) to authenticated;
select pg_temp.eq('مفرق: حبة', pg_temp.pr('cc','-',1), '1.1');
select pg_temp.eq('مفرق: كرتون بسعره', pg_temp.pr('cc','ctn',1), '24');
select pg_temp.eq('جملة: حبة', pg_temp.pr('cw','-',1), '0.95');
select pg_temp.eq('جملة: كرتون', pg_temp.pr('cw','ctn',1), '22.5');
select pg_temp.eq('قائمة: خصم 10٪ من الجملة', pg_temp.pr('cr','ctn',9), '20.25');
select pg_temp.eq('قائمة: سعر الكمية من 10 كراتين', pg_temp.pr('cr','ctn',10), '21');

\echo '── نقطة البيع'
select pg_temp.as_(6);
select pg_temp.eq('وردية', pg_temp.try('select (fn_open_shift(0) is not null)::text'), 'true');
create or replace function pg_temp.sale(items text, extra text default '{}') returns text language sql as $$ select format('select (fn_create_sale(%L)->>''total'')', (jsonb_build_object('items', items::jsonb, 'payments', '[]'::jsonb) || extra::jsonb)::text) $$;
grant execute on function pg_temp.sale(text,text) to authenticated;
select pg_temp.eq('بيع كرتون + حبتين نقداً', pg_temp.try(format($q$select fn_create_sale('{"items":[{"product_id":"%1$s","product_unit_id":"%2$s","qty":1,"unit_price":24},{"product_id":"%1$s","qty":2,"unit_price":1.1}],"payments":[{"payment_method_id":"%3$s","amount":26.2}]}')->>'total'$q$, pg_temp.g('rice'), pg_temp.g('ctn'), pg_temp.g('cash'))), '26.200');
select pg_temp.er('الكاشير لا يخفّض السعر من الطلب مباشرة', pg_temp.sale(format('[{"product_id":"%s","qty":1,"unit_price":1.0}]', pg_temp.g('rice'))), 'PRICE_CHANGED');
select pg_temp.er('الكاشير لا ينشئ عميل جملة', $q$insert into customers(name,phone,customer_type) values ('z','90009','wholesale')$q$, 'CUSTOMER_TERMS_FORBIDDEN');
select pg_temp.er('الكاشير لا يصدر فاتورة جملة', format($q$select fn_create_wholesale_sale('{"customer_id":"%s"}')$q$, pg_temp.g('cw')), 'FORBIDDEN');
select pg_temp.er('حليب منتهٍ لا يُباع', pg_temp.sale(format('[{"product_id":"%s","qty":1,"unit_price":0.3}]', pg_temp.g('milk'))), 'EXPIRED_STOCK');
reset role;
select pg_temp.eq('المخزون نقص 26 حبة', (select trim_scale(qty_on_hand)::text from stock_balances where branch_id=pg_temp.g('B1')::uuid and product_id=pg_temp.g('rice')::uuid), '454');

\echo '── أمر بيع: حجز وتسليم جزئي'
set role authenticated; select pg_temp.as_(5);
select pg_temp.s('so', fn_save_sales_order(jsonb_build_object('doc_kind','order','customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',10,'unit_price',22.5))))->>'id') is not null;
select pg_temp.eq('الأمر حجز 240', (select trim_scale(qty_reserved)::text from stock_balances where branch_id=pg_temp.g('B1')::uuid and product_id=pg_temp.g('rice')::uuid), '240');
select pg_temp.as_(6);
select pg_temp.er('المحجوز لا يبيعه الكاشير', pg_temp.sale(format('[{"product_id":"%s","product_unit_id":"%s","qty":9,"unit_price":24}]', pg_temp.g('rice'), pg_temp.g('ctn'))), 'INSUFFICIENT_STOCK');
select pg_temp.as_(5);
select pg_temp.s('inv', r->>'id') is not null, pg_temp.eq('تسليم 4 كراتين بفاتورة آجلة', r->>'remaining', '90.000'), pg_temp.eq('سند تسليم تلقائي', (r->'delivery'->>'note_no' like 'DEL-B1-%')::text, 'true'), pg_temp.s('dn', r->'delivery'->>'id') is not null
  from fn_create_wholesale_sale(jsonb_build_object('customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'sales_order_id',pg_temp.g('so'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',4,'unit_price',22.5)),'delivery',jsonb_build_object('later',true))) r;
select pg_temp.eq('الأمر مسلَّم جزئياً والمتبقي محجوز', (select status from sales_orders where id=pg_temp.g('so')::uuid)||(select trim_scale(qty_reserved) from stock_balances where branch_id=pg_temp.g('B1')::uuid and product_id=pg_temp.g('rice')::uuid), 'partially_delivered144');
select pg_temp.er('لا يُسلَّم أكثر من الفاتورة', format($q$select fn_create_delivery_note('{"invoice_id":"%s"}')$q$, pg_temp.g('inv')), 'NOTHING_TO_DELIVER');
select pg_temp.er('التسليم يحتاج اسم المستلم', format($q$select fn_set_delivery_status('%s','{"status":"delivered"}')$q$, pg_temp.g('dn')), 'RECEIVER_REQUIRED');
select pg_temp.eq('تسليم ناقص كرتوناً', (fn_set_delivery_status(pg_temp.g('dn')::uuid, jsonb_build_object('status','delivered','received_by','سالم','items',(select jsonb_agg(jsonb_build_object('id',id,'delivered_qty',72)) from delivery_note_items where note_id=pg_temp.g('dn')::uuid)))->>'short_qty'), '24.000');
select pg_temp.eq('الكرتون الناقص قابل لسند جديد', (select trim_scale(remaining)::text from fn_invoice_undelivered(pg_temp.g('inv')::uuid)), '24');
select pg_temp.eq('إكمال الأمر يغلقه', (select fn_create_wholesale_sale(jsonb_build_object('customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'sales_order_id',pg_temp.g('so'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',6,'unit_price',22.5))))->>'total'), '135.000');
select pg_temp.eq('مغلق وبلا حجز', (select status from sales_orders where id=pg_temp.g('so')::uuid)||(select trim_scale(qty_reserved) from stock_balances where branch_id=pg_temp.g('B1')::uuid and product_id=pg_temp.g('rice')::uuid), 'converted0');
select pg_temp.er('أمر مغلق لا يُنفَّذ ثانية', format($q$select fn_create_wholesale_sale('{"customer_id":"%s","branch_id":"%s","sales_order_id":"%s","items":[{"product_id":"%s","qty":1,"unit_price":1}]}')$q$, pg_temp.g('cw'), pg_temp.g('B1'), pg_temp.g('so'), pg_temp.g('rice')), 'ORDER_CLOSED');
select pg_temp.er('تحت الحد الأدنى', format($q$select fn_create_wholesale_sale('{"customer_id":"%s","branch_id":"%s","items":[{"product_id":"%s","qty":1,"unit_price":0.85}]}')$q$, pg_temp.g('cw'), pg_temp.g('B1'), pg_temp.g('rice')), 'PRICE_BELOW_MIN');
select pg_temp.er('مدير الفرع لا يبيع من المخزن الرئيسي', format($q$select fn_create_wholesale_sale('{"customer_id":"%s","branch_id":"%s","items":[]}')$q$, pg_temp.g('cw'), pg_temp.g('MAIN')), 'FORBIDDEN_BRANCH');
select pg_temp.eq('مرتجع جملة بلا وردية', (select fn_post_sales_return(jsonb_build_object('invoice_id',pg_temp.g('inv'),'items',jsonb_build_array(jsonb_build_object('invoice_item_id',(select id from sales_invoice_items where invoice_id=pg_temp.g('inv')::uuid),'qty',24))))->>'credit_amount'), '22.500');
select pg_temp.eq('المرتجع يُخصم من المتبقي للتسليم', (select trim_scale(remaining)::text from fn_invoice_undelivered(pg_temp.g('inv')::uuid)), '0');

\echo '── التحصيل على عدة فواتير'
select pg_temp.eq('200 على 67.5 ثم 132.5', (select (r->'allocations'->0->>'amount')||'|'||(r->'allocations'->1->>'amount')||'|'||(r->>'on_account') from fn_collect_payment(jsonb_build_object('customer_id',pg_temp.g('cw'),'amount',200,'payment_method_id',pg_temp.g('cash'))) r), '67.500|132.500|0.000');
select pg_temp.er('توزيع أكبر من المبلغ', format($q$select fn_collect_payment('{"customer_id":"%s","amount":1,"payment_method_id":"%s","allocations":[{"invoice_id":"%s","amount":2}]}')$q$, pg_temp.g('cw'), pg_temp.g('cash'), pg_temp.g('inv')), 'ALLOCATION_EXCEEDS_AMOUNT');
select pg_temp.er('فاتورة مسددة مرفوضة', format($q$select fn_collect_payment('{"customer_id":"%s","amount":1,"payment_method_id":"%s","allocations":[{"invoice_id":"%s","amount":1}]}')$q$, pg_temp.g('cw'), pg_temp.g('cash'), pg_temp.g('inv')), 'INVALID_INVOICE');
select pg_temp.eq('الزائد يبقى على الحساب', (select r->>'on_account' from fn_collect_payment(jsonb_build_object('customer_id',pg_temp.g('cw'),'amount',10,'payment_method_id',pg_temp.g('cash'))) r), '7.500');

\echo '── المندوبون'
insert into sales_routes (name, branch_id, rep_id, visit_days) select 'خط الشمال', pg_temp.g('B1')::uuid, (select id from employees where full_name='e7'), array[0,1,2,3,4,5,6]::smallint[];
select pg_temp.s('rt', (select id::text from sales_routes)) is not null;
select pg_temp.eq('ربط عميلين بالخط', fn_set_route_customers(pg_temp.g('rt')::uuid, array[pg_temp.g('cr'), pg_temp.g('cw')]::uuid[])::text, '2');
select pg_temp.as_(7);
select pg_temp.eq('كشف المندوب بالترتيب', (select string_agg(customer_name, ',') from fn_route_sheet()), 'مطعم,جملة');
select pg_temp.s('ro', fn_save_sales_order(jsonb_build_object('doc_kind','order','customer_id',pg_temp.g('cr'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',2,'unit_price',22))))->>'id') is not null;
select pg_temp.eq('طلب المندوب يُنسب له', (select (rep_id = internal_my_employee())::text from sales_orders where id = pg_temp.g('ro')::uuid), 'true');
select pg_temp.eq('تسجيل زيارة', (fn_log_visit(jsonb_build_object('customer_id',pg_temp.g('cr'),'result','order')) is not null)::text, 'true');
select pg_temp.er('المندوب لا يبيع تحت الحد الأدنى', format($q$select fn_save_sales_order('{"doc_kind":"order","customer_id":"%s","items":[{"product_id":"%s","qty":1,"unit_price":0.5}]}')$q$, pg_temp.g('cr'), pg_temp.g('rice')), 'PRICE_BELOW_MIN');
select pg_temp.as_(8);
select pg_temp.eq('مندوب آخر لا يرى الخط', (select count(*)::text from fn_route_sheet())||(select count(*) from sales_routes)||(select count(*) from rep_visits), '000');
select pg_temp.er('ولا يسجّل زيارة لعميل غيره', format($q$select fn_log_visit('{"customer_id":"%s","result":"order"}')$q$, pg_temp.g('cr')), 'FORBIDDEN');
select pg_temp.as_(5);
select pg_temp.eq('أداء المندوب', (select visits||'/'||orders||'/'||orders_total from fn_rep_performance(current_date-1, current_date+1) where rep_name='e7'), '1/1/44.000');

\echo '── النواقص والشراء بالكرتون'
select pg_temp.as_(2);
select pg_temp.eq('بيع يُنزل المخزون تحت الحد', (select fn_create_wholesale_sale(jsonb_build_object('customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',6,'unit_price',22.5))))->>'total'), '135.000');
select pg_temp.eq('اقتراح بالكرتون من المورد', (select supplier_name||'|'||unit_name||'|'||suggest_units||'|'||trim_scale(on_hand-reserved) from fn_reorder_suggestions(pg_temp.g('B1')::uuid)), 'مورد أرز|كرتون|9|46');
select pg_temp.s('po', r->0->>'id') is not null, pg_temp.eq('أمر شراء واحد', jsonb_array_length(r)::text, '1') from fn_create_reorder_pos(pg_temp.g('B1')::uuid, jsonb_build_array(jsonb_build_object('supplier_id',pg_temp.g('sup'),'product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',9,'unit_cost',19.7))) r;
select pg_temp.eq('إجمالي أمر الشراء بلا كسور', (select total::text from purchase_orders where id=pg_temp.g('po')::uuid), '177.300');
select pg_temp.eq('لا يُقترح مرتين', (select count(*)::text from fn_reorder_suggestions(pg_temp.g('B1')::uuid)), '0');
select pg_temp.as_(1);
select pg_temp.eq('اعتماد أمر الشراء', pg_temp.try(format($q$select 'x' from fn_set_purchase_order_status('%s', 'approved')$q$, pg_temp.g('po'))), 'x');
select pg_temp.eq('استلام بالكرتون', (select r->>'total' from fn_post_purchase(jsonb_build_object('branch_id',pg_temp.g('B1'),'supplier_id',pg_temp.g('sup'),'purchase_order_id',pg_temp.g('po'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('rice'),'product_unit_id',pg_temp.g('ctn'),'qty',9,'unit_cost',19.7)))) r), '177.300');
select pg_temp.eq('أمر الشراء مستلَم', (select status from purchase_orders where id=pg_temp.g('po')::uuid), 'received');
select pg_temp.eq('النسخ الاحتياطي يشمل الجداول الجديدة', (fn_backup_export('t')->'tables' ? 'delivery_notes')::text, 'true');
reset role;
commit;   -- القيود تُرحَّل عند إتمام المعاملة

\echo '── المحاسبة والمخزون'
select pg_temp.eq('كل القيود متوازنة', (select count(*)::text from (select entry_id from journal_lines group by 1 having abs(sum(debit)-sum(credit)) > 0.0005) x), '0');
select pg_temp.eq('ذمة العميل = فواتيره − المقبوض على الحساب', (select (select sum(debit-credit) from journal_lines where party_type='customer' and party_id=pg_temp.g('cw')::uuid)::text), (select (sum(remaining)-7.5)::text from sales_invoices where customer_id=pg_temp.g('cw')::uuid));
select pg_temp.eq('الدفعات السعرية = الرصيد', (select count(*)::text from stock_balances b where qty_on_hand <> coalesce((select sum(qty_on_hand) from stock_layers l where l.branch_id=b.branch_id and l.product_id=b.product_id),0)), '0');
select pg_temp.eq('المحجوز = حجز الأوامر', (select sum(qty_reserved)::text from stock_balances), (select sum(reserved_qty)::text from sales_order_items));

