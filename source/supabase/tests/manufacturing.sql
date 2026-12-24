-- اختبار التصنيع وتكلفة المكونات والخدمة ومستند التالف (patch_49)
-- على قاعدة جديدة مؤقتة (كل سطر عملية مستقلة لأن قيود البيع والشراء تُكتب عند نهايتها): psql -f manufacturing.sql ← كل سطر يجب أن يبدأ بـ ok
\set QUIET 1
\pset tuples_only on
\pset format unaligned
\set ON_ERROR_STOP 1
insert into branches(code,name,type) values ('B1','فرع 1','branch'),('B2','فرع 2','branch');
create temp table k(n text primary key, v text); grant all on k to authenticated;
create function pg_temp.g(a text) returns uuid language sql as $$ select v::uuid from k where n=a $$;
create function pg_temp.s(a text,b text) returns text language sql as $$ insert into k values(a,b) on conflict(n) do update set v=excluded.v returning v $$;
create function pg_temp.as_(n int) returns void language sql as $$ select set_config('request.jwt.claim.sub','0000000'||n||'-0000-0000-0000-000000000000',false) $$;
create function pg_temp.eq(l text,a text,b text) returns text language sql as $$ select case when a=b then 'ok   ' else 'FAIL ' end||l||case when a=b then '' else ' → got ['||coalesce(a,'null')||'] want ['||b||']' end $$;
create function pg_temp.er(l text,q text,e text) returns text language plpgsql as $$ declare v text; begin execute q into v; return 'FAIL '||l||' → no error ['||coalesce(v,'null')||']'; exception when others then return case when sqlerrm like e||'%' then 'ok   ' else 'FAIL ' end||l||case when sqlerrm like e||'%' then '' else ' → ['||sqlerrm||']' end; end $$;
create function pg_temp.q(p text,b text default 'B1') returns text language sql security definer as $$ select trim_scale(coalesce((select qty_on_hand from public.stock_balances where product_id=(select v::uuid from k where n=p) and branch_id=(select v::uuid from k where n=b)),0))::text $$;
create function pg_temp.avg_(p text) returns text language sql security definer as $$ select trim_scale(round(avg_cost,4))::text from public.stock_balances where product_id=(select v::uuid from k where n=p) and branch_id=(select v::uuid from k where n='B1') $$;
-- قيمة المخزون بالدفعات مقابل حساب المخزون في الدفاتر، وتوازن الرصيد مع دفعاته
create function pg_temp.sound(l text) returns text language plpgsql security definer as $$
declare t record; begin
  select (select coalesce(sum(debit-credit),0) from public.journal_lines where account_id=public.internal_acc('inventory')) gl,
   (select coalesce(sum(qty_on_hand*unit_cost),0) from public.stock_layers) lay,
   (select count(*) from public.stock_balances b where qty_on_hand<>coalesce((select sum(qty_on_hand) from public.stock_layers x where x.branch_id=b.branch_id and x.product_id=b.product_id),0)) bad,
   (select count(*) from (select 1 from public.journal_lines group by entry_id having sum(debit)<>sum(credit)) z) unb,
   (select count(*) from public.product_batches where qty_remaining<0 or qty_remaining>qty_received) neg into t;
  if abs(t.gl-t.lay)<=0.02 and t.bad=0 and t.unb=0 and t.neg=0 then return 'ok   '||l; end if;
  return 'FAIL '||l||format(' → GL %s layers %s bad %s unbalanced %s neg %s',t.gl,t.lay,t.bad,t.unb,t.neg);
end $$;
grant execute on all functions in schema pg_temp to authenticated;
insert into auth.users(id) select ('0000000'||n||'-0000-0000-0000-000000000000')::uuid from generate_series(1,5) n;
insert into employees(full_name,branch_id) select 'e'||n,(select id from branches where code='B1') from generate_series(1,5) n;
insert into profiles(id,branch_id,role_id,username,full_name,employee_id) select ('0000000'||n||'-0000-0000-0000-000000000000')::uuid,(select id from branches where code='B1'),(select id from roles where code=(array['super_admin','sales_staff','branch_manager','accountant','warehouse_manager'])[n]),'u'||n,'u'||n,(select id from employees where full_name='e'||n) from generate_series(1,5) n;
insert into suppliers(name) values('مورد'); insert into customers(name,phone,customer_type,payment_terms_days) values('جملة','90001','wholesale',30);
insert into k select code,id::text from branches where code in('B1','B2');
insert into k select 'cash',id::text from payment_methods where type='cash' and coalesce(currency_code,'OMR')='OMR' order by created_at limit 1; insert into k select 'sup',id::text from suppliers; insert into k select 'cw',id::text from customers where phone='90001';
set role authenticated; select pg_temp.as_(1);
insert into products(sku,name,cost_price,retail_price,wholesale_price,min_stock,track_expiry) values
 ('FL','دقيق',0,1,0,5,false),('SU','سكر',0,1,0,0,false),('MK','حليب',0,1,0,0,true),('BX','علبة',0,0.2,0,0,false),('MX','خلطة',0,3,0,0,false),('CK','كيك',0,4,3.5,0,true);
insert into products(sku,name,retail_price,wholesale_price,kind,min_stock) values ('LT','لاتيه',1.5,1.4,'kit',9),('SV','تركيب',5,5,'service',0);
insert into k select sku,id::text from products;
do $$ begin perform fn_save_product_units(pg_temp.g('FL'),'[{"name":"كيس","factor":25}]'); end $$; insert into k select 'bag',id::text from product_units where name='كيس';
select pg_temp.eq('الحد الأدنى لا ينطبق على ما لا رصيد له',(select trim_scale(min_stock)::text from products where sku='LT'),'0');
do $$ declare r jsonb; begin
 r:=fn_post_purchase(jsonb_build_object('branch_id',pg_temp.g('B1'),'supplier_id',pg_temp.g('sup'),'items',jsonb_build_array(
  jsonb_build_object('product_id',pg_temp.g('FL'),'product_unit_id',pg_temp.g('bag'),'qty',2,'unit_cost',10),jsonb_build_object('product_id',pg_temp.g('SU'),'qty',20,'unit_cost',0.5),
  jsonb_build_object('product_id',pg_temp.g('MK'),'qty',10,'unit_cost',0.8,'batch_no','a','expiry_date',(current_date+3)::text),jsonb_build_object('product_id',pg_temp.g('MK'),'qty',10,'unit_cost',1,'batch_no','b','expiry_date',(current_date+20)::text),
  jsonb_build_object('product_id',pg_temp.g('BX'),'qty',100,'unit_cost',0.05)))); end $$;
select pg_temp.sound('بعد الشراء');

\echo '── المكونات'
select pg_temp.eq('مكونات الخلطة',(fn_save_recipe(pg_temp.g('MX'),jsonb_build_object('yield_qty',10,'extra_cost',1,'items',jsonb_build_array(jsonb_build_object('component_id',pg_temp.g('FL'),'qty',5,'waste_pct',10),jsonb_build_object('component_id',pg_temp.g('SU'),'qty',2)))))->>'items','2');
select pg_temp.eq('كيك من خلطة وحليب وعلبة',(fn_save_recipe(pg_temp.g('CK'),jsonb_build_object('yield_qty',1,'items',jsonb_build_array(jsonb_build_object('component_id',pg_temp.g('MX'),'qty',0.5),jsonb_build_object('component_id',pg_temp.g('MK'),'qty',0.25),jsonb_build_object('component_id',pg_temp.g('BX'),'qty',1)))))->>'items','3');
select pg_temp.eq('لاتيه يُجهز عند البيع',(fn_save_recipe(pg_temp.g('LT'),jsonb_build_object('extra_cost',9,'items',jsonb_build_array(jsonb_build_object('component_id',pg_temp.g('MK'),'qty',0.2),jsonb_build_object('component_id',pg_temp.g('SU'),'qty',0.015),jsonb_build_object('component_id',pg_temp.g('BX'),'qty',1)))))->>'items','3');
select pg_temp.eq('المجهز عند البيع بلا أجور محمّلة',(fn_recipe(pg_temp.g('LT'))->>'extra_cost'),'0.000');
select pg_temp.eq('تكلفته محسوبة: 0.2×0.9+0.015×0.5+0.05',(select trim_scale(cost_price)::text from (select (fn_recipe_report()) r) x, lateral (select (e->>'cost')::numeric cost_price from jsonb_array_elements(r) e where e->>'name'='لاتيه') y),'0.238');
select pg_temp.er('الخلطة لا تدور على نفسها',format($q$select fn_save_recipe(%L,'{"items":[{"component_id":"%s","qty":1}]}')$q$,pg_temp.g('MX'),pg_temp.g('CK')),'RECIPE_CYCLE');
select pg_temp.er('الخدمة ليست مكوّناً',format($q$select fn_save_recipe(%L,'{"items":[{"component_id":"%s","qty":1}]}')$q$,pg_temp.g('MX'),pg_temp.g('SV')),'COMPONENT_NOT_STOCK');
select pg_temp.er('مكوّن مكرر',format($q$select fn_save_recipe(%L,'{"items":[{"component_id":"%2$s","qty":1},{"component_id":"%2$s","qty":1}]}')$q$,pg_temp.g('MX'),pg_temp.g('FL')),'COMPONENT_TWICE');
select pg_temp.er('كمية أصغر مما يسجله المخزون',format($q$select fn_save_recipe(%L,'{"items":[{"component_id":"%s","qty":0.0004}]}')$q$,pg_temp.g('LT'),pg_temp.g('SU')),'RECIPE_QTY_SMALL');
select pg_temp.eq('الرفض لم يمس المكونات المحفوظة',jsonb_array_length(fn_recipe(pg_temp.g('MX'))->'items')||'/'||jsonb_array_length(fn_recipe(pg_temp.g('LT'))->'items'),'2/3');

\echo '── أمر التصنيع'
select pg_temp.s('p0',(fn_post_production(jsonb_build_object('branch_id',pg_temp.g('B1'),'product_id',pg_temp.g('MX'),'qty',20,'draft',true)))->>'id') is null;
select pg_temp.eq('المسودة لا تمس المخزون',pg_temp.q('FL')||'/'||pg_temp.q('MX'),'50/0');
select pg_temp.eq('التنفيذ: 11 دقيق + 4 سكر + أجور 2',(select round((r->>'unit_cost')::numeric,4)::text from fn_post_production(jsonb_build_object('id',pg_temp.g('p0'))) r),'0.4200');
select pg_temp.eq('الرصيد بعده',pg_temp.q('FL')||'/'||pg_temp.q('SU')||'/'||pg_temp.q('MX')||'/'||pg_temp.avg_('MX'),'39/16/20/0.42');
select pg_temp.er('لا يُنفذ مرتين',format($q$select fn_post_production('{"id":"%s"}')$q$,pg_temp.g('p0')),'ORDER_CLOSED');
select pg_temp.sound('الدفاتر بعد التصنيع');
reset role; select pg_temp.eq('الأجور المحمّلة في حسابها',(select trim_scale(sum(credit-debit))::text from journal_lines where account_id=internal_acc('production_absorbed')),'2'); set role authenticated;
select pg_temp.er('كيك بلا تاريخ صلاحية',format($q$select fn_post_production('{"branch_id":"%s","product_id":"%s","qty":4}')$q$,pg_temp.g('B1'),pg_temp.g('CK')),'EXPIRY_REQUIRED');
select pg_temp.er('نقص مكوّن يوقف التصنيع',format($q$select fn_post_production('{"branch_id":"%s","product_id":"%s","qty":400,"expiry_date":"2099-01-01"}')$q$,pg_temp.g('B1'),pg_temp.g('CK')),'COMPONENT_SHORT');
select pg_temp.eq('ولا يترك أثراً',pg_temp.q('MX')||'/'||pg_temp.q('MK')||'/'||(select count(*) from production_orders),'20/20/1');
select pg_temp.s('p1',r->>'id') is null, pg_temp.eq('كيك بكميات فعلية تخالف المكونات',round((r->>'unit_cost')::numeric,4)::text,'0.4700') from fn_post_production(jsonb_build_object('branch_id',pg_temp.g('B1'),'product_id',pg_temp.g('CK'),'qty',10,'expiry_date',(current_date+5)::text,'client_ref','22222222-2222-2222-2222-222222222222','items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('MX'),'qty',5),jsonb_build_object('product_id',pg_temp.g('MK'),'qty',2.5),jsonb_build_object('product_id',pg_temp.g('BX'),'qty',12)))) r;
select pg_temp.eq('الضغط المزدوج لا يصنع مرتين',(fn_post_production(jsonb_build_object('branch_id',pg_temp.g('B1'),'product_id',pg_temp.g('CK'),'qty',10,'client_ref','22222222-2222-2222-2222-222222222222'))->>'duplicate')||pg_temp.q('CK'),'true10');
select pg_temp.eq('الأقرب انتهاءً يُصرف أولاً',(select string_agg(batch_no||trim_scale(qty_remaining),',' order by batch_no) from product_batches where product_id=pg_temp.g('MK')),'a7.5,b10');
select pg_temp.eq('للكيك دفعة بصلاحيته',(select (expiry_date-current_date)||'/'||trim_scale(qty_remaining) from product_batches where product_id=pg_temp.g('CK')),'5/10');
select pg_temp.sound('الدفاتر بعد الكيك');

\echo '── الإلغاء'
select pg_temp.er('الإلغاء يحتاج سبباً',format('select fn_cancel_production(%L)',pg_temp.g('p1')),'REASON_REQUIRED');
select pg_temp.eq('إلغاء الكيك',(fn_cancel_production(pg_temp.g('p1'),'خطأ'))->>'status','cancelled');
select pg_temp.eq('عاد كل شيء كما كان',pg_temp.q('CK')||'/'||pg_temp.q('MX')||'/'||pg_temp.q('MK')||'/'||pg_temp.q('BX')||'/'||pg_temp.avg_('MX')||'/'||pg_temp.avg_('BX'),'0/20/20/100/0.42/0.05');
select pg_temp.eq('والدفعات أيضاً',(select string_agg(batch_no||trim_scale(qty_remaining),',' order by batch_no) from product_batches where product_id=pg_temp.g('MK'))||(select trim_scale(qty_remaining) from product_batches where product_id=pg_temp.g('CK')),'a10,b100');
select pg_temp.sound('الدفاتر بعد الإلغاء');
select pg_temp.er('ملغى لا يُلغى ثانية',format($q$select fn_cancel_production(%L,'x')$q$,pg_temp.g('p1')),'ORDER_CLOSED');
select pg_temp.s('p2',(fn_post_production(jsonb_build_object('branch_id',pg_temp.g('B1'),'product_id',pg_temp.g('CK'),'qty',10,'expiry_date',(current_date+5)::text)))->>'id') is null;
select pg_temp.er('خلطة استُهلك منها لا يُلغى أمرها',format($q$select fn_cancel_production(%L,'x')$q$,pg_temp.g('p0')),'PRODUCTION_USED');

\echo '── البيع'
select pg_temp.eq('المتاح للبيع: حليب 17.5÷0.2 مقابل علب',(select string_agg(case when qty=999999 then 'خدمة' else trim_scale(qty)::text end,',' order by qty) from fn_sellable(pg_temp.g('B1'))),'87.5,خدمة');
select pg_temp.as_(2); do $$ begin perform fn_open_shift(0); end $$;
select pg_temp.s('i1',r->>'id') is null, pg_temp.eq('فاتورة: 3 لاتيه + تركيب + كيك + سكر',r->>'total','14.500') from fn_create_sale(jsonb_build_object('items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('LT'),'qty',3,'unit_price',1.5),jsonb_build_object('product_id',pg_temp.g('SV'),'qty',1,'unit_price',5),jsonb_build_object('product_id',pg_temp.g('CK'),'qty',1,'unit_price',4),jsonb_build_object('product_id',pg_temp.g('SU'),'qty',1,'unit_price',1)),'payments',jsonb_build_array(jsonb_build_object('payment_method_id',pg_temp.g('cash'),'amount',14.5)))) r;
select pg_temp.eq('خُصمت المكونات والكيك والسكر',pg_temp.q('MK')||'/'||pg_temp.q('SU')||'/'||pg_temp.q('BX')||'/'||pg_temp.q('CK'),'16.9/14.955/87/9');
reset role;
select pg_temp.eq('تكلفة اللاتيه = مكوناته، والخدمة صفر',(select string_agg(p.sku||trim_scale(i.unit_cost),',' order by p.sku) from sales_invoice_items i join products p on p.id=i.product_id where i.invoice_id=pg_temp.g('i1') and p.sku in('LT','SV')),'LT0.2175,SV0');
select pg_temp.eq('لا رصيد وهمي للخدمة أو اللاتيه',(select count(*)::text from stock_balances where product_id in(pg_temp.g('LT'),pg_temp.g('SV'))),'0');
set role authenticated;
select pg_temp.sound('الدفاتر بعد البيع');
select pg_temp.er('نقص مكوّن يوقف البيع',format($q$select fn_create_sale('{"items":[{"product_id":"%s","qty":90,"unit_price":1.5}],"payments":[]}')$q$,pg_temp.g('LT')),'COMPONENT_SHORT');
select pg_temp.er('مكوّن مشترك بين بندين يُحسب مجموعاً',format($q$select fn_create_sale('{"items":[{"product_id":"%1$s","qty":60,"unit_price":1.5},{"product_id":"%2$s","qty":5,"unit_price":1}],"payments":[]}')$q$,pg_temp.g('LT'),pg_temp.g('MK')),'INSUFFICIENT_STOCK');
select pg_temp.er('الكاشير لا يرى المكونات',format('select fn_recipe(%L)',pg_temp.g('LT')),'FORBIDDEN');
select pg_temp.er('ولا يقرأ جداولها','select count(*)::text from recipe_items','permission denied');
select pg_temp.er('ولا يصنّع',format($q$select fn_post_production('{"branch_id":"%s","product_id":"%s","qty":1}')$q$,pg_temp.g('B1'),pg_temp.g('MX')),'FORBIDDEN');

\echo '── المرتجع والاستبدال'
select pg_temp.as_(1); do $$ begin perform fn_open_shift(0); end $$;
create function pg_temp.li(s text) returns text language sql as $$ select i.id::text from sales_invoice_items i join products p on p.id=i.product_id where i.invoice_id=pg_temp.g('i1') and p.sku=s $$; grant execute on function pg_temp.li(text) to authenticated;
create function pg_temp.ret(s text,q numeric,c text) returns text language sql as $$ select fn_post_sales_return(jsonb_build_object('invoice_id',pg_temp.g('i1'),'refund_method_id',pg_temp.g('cash'),'items',jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('invoice_item_id',pg_temp.li(s),'qty',q,'condition',c)))))->>'refund_amount' $$; grant execute on function pg_temp.ret(text,numeric,text) to authenticated;
select pg_temp.eq('مرتجع لاتيه: الافتراضي لا تعود المكونات',pg_temp.ret('LT',1,null)||'/'||pg_temp.q('MK')||'/'||pg_temp.q('BX'),'1.500/16.9/87');
select pg_temp.sound('الدفاتر بعده');
select pg_temp.eq('مرتجع لاتيه سليم: تعود مكونات واحد',pg_temp.ret('LT',1,'resalable')||'/'||pg_temp.q('MK')||'/'||pg_temp.q('SU')||'/'||pg_temp.q('BX'),'1.500/17.1/14.97/88');
select pg_temp.eq('مرتجع الخدمة مال فقط',pg_temp.ret('SV',1,null)||'/'||(select count(*) from damaged_items where product_id=pg_temp.g('SV')),'5.000/0');
select pg_temp.eq('مرتجع الكيك يعود للمخزون',pg_temp.ret('CK',1,null)||'/'||pg_temp.q('CK'),'4.000/10');
select pg_temp.er('لا يُرجع أكثر مما بيع',format('select pg_temp.ret(%L,2,null)','LT'),'RETURN_EXCEEDS_SOLD');
select pg_temp.sound('الدفاتر بعد المرتجعات');
select pg_temp.eq('استبدال لاتيه سليم بلاتيهين',(fn_post_exchange(jsonb_build_object('invoice_id',pg_temp.g('i1'),'settlement_method_id',pg_temp.g('cash'),'returned',jsonb_build_array(jsonb_build_object('invoice_item_id',pg_temp.li('LT'),'qty',1,'condition','resalable')),'given',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('LT'),'qty',2,'unit_price',1.5)))))->>'difference'||'/'||pg_temp.q('MK')||'/'||pg_temp.q('BX'),'1.500/16.9/87');
reset role; select pg_temp.eq('الداخل لا يتجاوز الخارج لأي بند',(select count(*)::text from (select line_id,component_id from sale_components group by 1,2 having sum(qty_in)>sum(qty_out)) z),'0'); set role authenticated;
select pg_temp.sound('الدفاتر بعد الاستبدال');

\echo '── الجملة وأوامر البيع'
do $$ declare r jsonb; begin
 r:=fn_save_sales_order(jsonb_build_object('doc_kind','order','customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('LT'),'qty',5,'unit_price',1.4),jsonb_build_object('product_id',pg_temp.g('SV'),'qty',1,'unit_price',5),jsonb_build_object('product_id',pg_temp.g('CK'),'qty',2,'unit_price',3.5)))); perform pg_temp.s('so',r->>'id');
 r:=fn_create_wholesale_sale(jsonb_build_object('customer_id',pg_temp.g('cw'),'branch_id',pg_temp.g('B1'),'sales_order_id',pg_temp.g('so'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('LT'),'qty',5,'unit_price',1.4),jsonb_build_object('product_id',pg_temp.g('SV'),'qty',1,'unit_price',5),jsonb_build_object('product_id',pg_temp.g('CK'),'qty',2,'unit_price',3.5)))); perform pg_temp.s('i2',r->>'id'); end $$;
select pg_temp.eq('أمر بيع فيه خدمة ومجهز اكتمل بلا حجز عالق',(select status from sales_orders where id=pg_temp.g('so'))||(select coalesce(sum(qty_reserved),0)::text from stock_balances),'converted0.000');
select pg_temp.eq('الخدمة لا تدخل سند التسليم',(select string_agg(product_name,',' order by product_name) from fn_invoice_undelivered(pg_temp.g('i2')) where remaining>0),'كيك,لاتيه');
select pg_temp.sound('الدفاتر بعد الجملة');

\echo '── الحراسة'
select pg_temp.er('لا شراء للخدمة',format($q$select fn_post_purchase('{"branch_id":"%s","supplier_id":"%s","items":[{"product_id":"%s","qty":1,"unit_cost":1}]}')$q$,pg_temp.g('B1'),pg_temp.g('sup'),pg_temp.g('SV')),'NOT_STOCKED');
select pg_temp.er('لا تسوية للمجهز عند البيع',format($q$select fn_post_stock_adjustment('{"branch_id":"%s","kind":"increase","items":[{"product_id":"%s","qty":1,"unit_cost":1}]}')$q$,pg_temp.g('B1'),pg_temp.g('LT')),'NOT_STOCKED');
select pg_temp.er('منتج له رصيد لا يصبح خدمة',format($q$update products set kind='service' where id=%L returning id::text$q$,pg_temp.g('CK')),'KIND_HAS_STOCK');
insert into products(sku,name,retail_price) values('Z0','صفر',1); insert into k select 'Z0',id::text from products where sku='Z0';
do $$ begin perform fn_save_recipe(pg_temp.g('CK'),jsonb_build_object('yield_qty',1,'items',jsonb_build_array(jsonb_build_object('component_id',pg_temp.g('MX'),'qty',0.5),jsonb_build_object('component_id',pg_temp.g('MK'),'qty',0.25),jsonb_build_object('component_id',pg_temp.g('BX'),'qty',1),jsonb_build_object('component_id',pg_temp.g('Z0'),'qty',1)))); end $$;
select pg_temp.er('مكوّن مستعمل لا يصبح خدمة',format($q$update products set kind='service' where id=%L returning id::text$q$,pg_temp.g('Z0')),'KIND_IS_COMPONENT');
update products set kind='kit' where sku='SV'; 
select pg_temp.er('مجهز بلا مكونات لا يُباع',format($q$select fn_create_sale('{"items":[{"product_id":"%s","qty":1,"unit_price":5}],"payments":[]}')$q$,pg_temp.g('SV')),'RECIPE_MISSING'); update products set kind='service' where sku='SV';

\echo '── مستند التالف'
select pg_temp.eq('مستند بثلاثة أصناف',(select (r->>'items')||(r->>'doc_no' like 'WAS-B1-%')::text from fn_post_waste(jsonb_build_object('branch_id',pg_temp.g('B1'),'reason','انقطاع الكهرباء','items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('MK'),'qty',1),jsonb_build_object('product_id',pg_temp.g('LT'),'qty',2),jsonb_build_object('product_id',pg_temp.g('CK'),'qty',1)))) r),'3true');
select pg_temp.eq('المجهز أُتلف بمكوناته: 5 أسطر',(select count(*)||'/'||pg_temp.q('CK') from damaged_items where doc_id is not null),'5/7');
select pg_temp.sound('الدفاتر بعد التالف');
select pg_temp.er('الخدمة لا تتلف',format($q$select fn_post_waste('{"branch_id":"%s","items":[{"product_id":"%s","qty":1}]}')$q$,pg_temp.g('B1'),pg_temp.g('SV')),'NOT_STOCKED');
select pg_temp.as_(3);
select pg_temp.eq('فوق الحد يحتاج اعتماداً ولا يخصم',(select (r->>'pending_approval')||pg_temp.q('FL') from fn_post_waste(jsonb_build_object('branch_id',pg_temp.g('B1'),'loss_type','stolen','reason','فقد','items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('FL'),'qty',3),jsonb_build_object('product_id',pg_temp.g('SU'),'qty',1)))) r),'true39');
select pg_temp.as_(1);
select pg_temp.eq('الاعتماد ينفّذ المستند كاملاً',(select fn_approval_decide((select id from approval_requests where status='pending'),true)->>'status')||pg_temp.q('FL')||(select summary from approval_requests limit 1),'approved36مسروق/مفقود · 2 صنف · فقد');
select pg_temp.sound('الدفاتر بعد الاعتماد');

\echo '── الأدوار والتقارير'
select pg_temp.as_(3); select pg_temp.eq('مدير الفرع يصنّع',(fn_post_production(jsonb_build_object('branch_id',pg_temp.g('B1'),'product_id',pg_temp.g('MX'),'qty',1)))->>'status','done');
select pg_temp.er('ولا يغيّر المكونات',format($q$select fn_save_recipe(%L,'{"items":[]}')$q$,pg_temp.g('MX')),'FORBIDDEN');
select pg_temp.er('ولا يلغي منفَّذاً',format($q$select fn_cancel_production(%L,'x')$q$,pg_temp.g('p2')),'FORBIDDEN');
select pg_temp.er('ولا يصنّع في فرع آخر',format($q$select fn_post_production('{"branch_id":"%s","product_id":"%s","qty":1}')$q$,pg_temp.g('B2'),pg_temp.g('MX')),'FORBIDDEN_BRANCH');
select pg_temp.as_(1);
select pg_temp.eq('استهلاك وردية الكاشير: حليب 0.6',(select trim_scale((e->>'sold')::numeric)::text from jsonb_array_elements(fn_consumption(p_shift=>(select id from shifts where user_id='00000002-0000-0000-0000-000000000000'))->'components') e where e->>'name'='حليب'),'0.6');
select pg_temp.eq('استهلاك الفترة = الخارج − العائد: 3+2−2+5 لاتيه × 0.2',(select trim_scale((e->>'sold')::numeric)||'/'||trim_scale((e->>'production')::numeric)||'/'||trim_scale((e->>'waste')::numeric) from jsonb_array_elements(fn_consumption(current_date,current_date)->'components') e where e->>'name'='حليب'),'1.6/2.5/1.4');
do $$ declare c uuid; begin c:=fn_start_stock_count(pg_temp.g('B1'),'x'); update stock_count_items set actual_qty=system_qty - case when product_id=pg_temp.g('SU') then 2 else 0 end where count_id=c; perform fn_approve_stock_count(c); end $$;
select pg_temp.eq('فرق الجرد يظهر بجانب الاستهلاك',(select trim_scale((e->>'count_diff')::numeric)::text from jsonb_array_elements(fn_consumption(current_date,current_date)->'components') e where e->>'name'='سكر'),'-2');
do $$ declare r jsonb; begin r:=fn_post_purchase(jsonb_build_object('branch_id',pg_temp.g('B1'),'supplier_id',pg_temp.g('sup'),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('BX'),'qty',500,'unit_cost',0.09)))); end $$;
select pg_temp.eq('ارتفاع العلبة يظهر في المنتجات المتأثرة',(select string_agg((e->>'name')||(e->'raised'->0->>'name'),',' order by e->>'name') from jsonb_array_elements(fn_recipe_report()) e where jsonb_array_length(e->'raised')>0),'كيكعلبة,لاتيهعلبة');
reset role; update products set min_stock=1000 where id=pg_temp.g('MK'); set role authenticated;
select pg_temp.eq('إعادة الطلب ترى استهلاك المكونات',(select trim_scale(sold_30)::text from fn_reorder_suggestions(null) where product_name='حليب'),'4.1');
select pg_temp.eq('النسخة الاحتياطية تشمل الجداول الجديدة',(select count(*)::text from jsonb_object_keys(fn_backup_export(null)->'tables') t where t in('product_recipes','recipe_items','production_orders','production_order_items','sale_components','waste_docs')),'6');
do $$ begin perform fn_apply_activity('all'); perform fn_enter_activity('food'); end $$;
select pg_temp.er('موقوف في الغذائية حتى يُفعَّل',format('select fn_recipe(%L)',pg_temp.g('LT')),'FORBIDDEN');
select pg_temp.sound('الدفاتر في النهاية');
