import test from "node:test";
import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { parseTurn, nextField, validBrief } from "../lib/advisoryConversation.ts";

// Test only: replace I/O boundaries; run the actual matcher and checkout quote, never Kushki.
const injected = {
  "server-only":"",
  "@/lib/supabaseServer":"export const createSupabaseServerClient=async()=>globalThis.fixtureDB",
  "@/lib/supabaseAdmin":"export const createSupabaseAdminClient=()=>globalThis.fixtureDB",
  "@supabase/supabase-js":"export const createClient=()=>globalThis.fixtureDB",
  "next/cache":"export const revalidatePath=()=>{}",
};
registerHooks({resolve(spec,ctx,next){
  if(Object.hasOwn(injected,spec))return {url:"data:text/javascript,"+encodeURIComponent(injected[spec]),shortCircuit:true};
  if(spec==="@/lib/advisoryConversation")return next(new URL("../lib/advisoryConversation.ts",import.meta.url).href,ctx);
  if(spec==="./stockByDate")return next(new URL("../services/stockByDate.ts",import.meta.url).href,ctx);
  return next(spec,ctx);
}});
const {submitAdvisoryRequest}=await import("../services/advisoryService.ts");
const {buildCartQuote}=await import("../services/cartCheckoutService.ts");
const date="2099-05-18", later="2099-05-19";
const cats={events:[{slug:"boda",label:"Boda"}],venues:[{slug:"personalizado",label:"Personalizado"}],activities:[{slug:"dj",label:"DJ"}]};
const base=parseTurn("Tengo una boda para 80 personas en Loja, al aire libre, con DJ y hasta $300",undefined,cats);
test("pregunta solo la fecha pendiente y permite cambiarla",()=>{
  assert.equal(nextField(base),"event_date");
  const full={...base,...parseTurn(date,"event_date",cats)};
  assert.ok(validBrief(full));assert.equal(parseTurn(later,undefined,cats).event_date,later);
  assert.ok(!validBrief({...full,event_date:"2099-02-30"}));
});
function fixture(){
  const listings=["sonido","iluminacion"].map((category,i)=>({id:"l"+i,title:category,category,provider_id:"p"+i,daily_price:1000,specs:{},is_published:true,deleted_at:null,provider:{id:"p"+i,user_id:"vendor"+i,brand_name:"Marca "+i}}));
  const tables={event_types:[{base_score:1,audio_factor:1,lighting_factor:1}],venue_types:[],activity_types:[],guest_score_ranges:[{score:1}],ecs_thresholds:[],stage_thresholds:[],requirement_thresholds:[],
    listings,packages:[],equipment_units:listings.map((l,i)=>({listing_id:l.id,id:"u"+i,internal_status:"AVAILABLE"})),booking_units:[],availability_calendar:[],advisory_requests:[],advisory_proposals:[],advisory_training_data:[]};
  globalThis.fixtureDB={auth:{getUser:async()=>({data:{user:{id:"client"}}})},from(table){
    let data=tables[table],one=false;
    const chain={select(){return chain},single(){one=true;return chain},order(){return chain},or(){return chain},
      eq(key,v){if(["is_published","id","internal_status"].includes(key))data=data.filter(r=>r[key]===v);return chain},
      in(key,vs){if(["equipment_unit_id","listing_id","id"].includes(key))data=data.filter(r=>vs.includes(r[key]));return chain},
      is(){return chain},ilike(key){assert.equal(key,"address.city");return chain},lte(k,v){if(k==="start_date")data=data.filter(r=>r[k]<=v);return chain},
      gte(k,v){if(k==="end_date")data=data.filter(r=>r[k]>=v);return chain},
      insert(row){const item={id:table+data.length,...row};tables[table].push(item);data=[item];return chain},
      then(ok,bad){return Promise.resolve({data:one?data[0]:data,error:null}).then(ok,bad)}};
    return chain;
  }};
  return tables;
}
const quote=(event_date=date,budget_max=300)=>submitAdvisoryRequest({...base,event_date,budget_max});
test("ningún plan excede el presupuesto incluyendo comisión",async()=>{
  const db=fixture(); await quote(date,21.99);assert.equal(db.advisory_proposals.length,0);
  await quote(date,22);assert.equal(db.advisory_proposals[0].total,2200);
});
test("reservas y bloqueos agotan la fecha; un cambio de día recupera ambas marcas",async()=>{
  const db=fixture();db.availability_calendar.push({equipment_unit_id:"u0",start_date:date,end_date:date});
  db.booking_units.push({equipment_unit_id:"u1",booking:{start_date:date,end_date:date,status:"CONFIRMED"}});
  await quote();assert.equal(db.advisory_proposals.length,0);
  await quote(later);assert.deepEqual(db.advisory_proposals[0].items.map(i=>i.provider_id),["p0","p1"]);
  assert.ok(db.advisory_proposals[0].items[0].metrics.includes("Cobertura no registrada"));
});
test("checkout conserva el precio aceptado y rechaza la pérdida de stock",async()=>{
  const db=fixture();await quote();
  const p=db.advisory_proposals[0];p.status="accepted";p.request={client_id:"client",event_date:date};
  const cart={proposalId:p.id,startDate:date,endDate:date,items:p.items.map(i=>({listingId:i.listing_id,quantity:i.quantity}))};
  db.listings[0].daily_price=9000;
  const priced=await buildCartQuote(cart,"client");assert.equal(priced.total,2200);assert.equal(priced.providerCount,2);
  db.availability_calendar.push({equipment_unit_id:"u0",start_date:date,end_date:date});
  await assert.rejects(buildCartQuote(cart,"client"),/disponible/);
});
test("un paquete con varios proveedores conserva el desglose y la cobertura registrada",async()=>{
  const db=fixture();db.packages.push({id:"kit",title:"Kit",provider_id:"p0",daily_price:1250,specs:{cobertura_personas:90},is_published:true,deleted_at:null,
    items:db.listings.map(listing=>({quantity:1,listing}))});
  await quote(date,14);const p=db.advisory_proposals[0];
  assert.equal(p.total,1375);assert.equal(p.items.reduce((n,i)=>n+i.unit_price*i.quantity,0),1250);
  assert.ok(p.items.every(i=>i.metrics.includes("Cobertura del paquete: 90 personas")));
});
