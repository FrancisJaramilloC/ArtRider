"use server";

import { createSupabaseServerClient } from "@/lib/supabaseServer";
import { cleanPatch, questions, todayEC, type Brief, type Field } from "@/lib/advisoryConversation";
import { getEventTypes, getVenueTypes, getActivityTypes } from "./advisoryService";

// El modelo extrae datos; no recibe acceso al catálogo de precios, a SQL ni al carrito.
const active = new Set<string>();
export async function interpretMessage(message:string, field:Field|null):Promise<Brief> {
  const model=process.env.ADVISORY_OLLAMA_MODEL;
  if(!model || typeof message!=="string" || message.length>600 || (field!==null && !Object.hasOwn(questions,field))) return {};
  const db=await createSupabaseServerClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user || active.has(user.id) || active.size>=4) return {};
  active.add(user.id);
  try {
    const [events,venues,activities]=await Promise.all([getEventTypes(),getVenueTypes(),getActivityTypes()]);
    const catalogs={events,venues:[...venues,{slug:"personalizado",label:"Personalizado"}],activities};
    const enumeration=(opts:{slug:string}[])=>({type:"string",enum:opts.map(o=>o.slug)});
    const schema={type:"object",additionalProperties:false,properties:{
      event_type_slug:enumeration(events),venue_type_slug:enumeration(catalogs.venues),
      activities:{type:"array",items:enumeration(activities)},guest_count:{type:"integer"},
      event_city:{type:"string"},event_date:{type:"string"},budget_max:{type:"number"}
    }};
    const res=await fetch("http://127.0.0.1:11434/api/chat",{method:"POST",cache:"no-store",redirect:"error",
      headers:{"Content-Type":"application/json"},signal:AbortSignal.timeout(12000),
      body:JSON.stringify({model,format:schema,stream:false,options:{temperature:0,num_predict:200},messages:[
        {role:"system",content:"Extrae solo los campos explícitos o corregidos en el último mensaje. Omite lo desconocido. Fecha ISO, hoy en Ecuador: "+todayEC()+". Pregunta actual: "+(field?questions[field]:"correcciones")+". Esquema: "+JSON.stringify(schema)},
        {role:"user",content:message}
      ]})});
    if(!res.ok) return {};
    return cleanPatch(JSON.parse((await res.json()).message.content),catalogs);
  } catch {return {};} finally {active.delete(user.id);}
}
