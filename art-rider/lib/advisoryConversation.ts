import type { WizardInput } from "@/services/advisoryService";

export type Brief = Partial<WizardInput>;
export type Option = {slug:string; label:string};
export type Catalogs = {events:Option[]; venues:Option[]; activities:Option[]};
export const questions = {
  event_type_slug: "¿Qué tipo de evento estás organizando?",
  guest_count: "¿Para cuántas personas necesitas equipos?",
  venue_type_slug: "¿En qué tipo de espacio será?",
  activities: "¿Qué habrá en el evento? Puedes indicar varias actividades.",
  event_city: "¿En qué ciudad será?",
  event_date: "¿Qué fecha será el evento? Puedes escribirla como DD/MM/AAAA.",
  budget_max: "¿Cuál es tu presupuesto máximo en dólares, incluido el servicio?"
};
export type Field = keyof typeof questions;
export const fields = Object.keys(questions) as Field[];
export const nextField = (b:Brief) => fields.find(k => b[k] === undefined);
export function todayEC() {
  return new Intl.DateTimeFormat("en-CA",{timeZone:"America/Guayaquil",year:"numeric",month:"2-digit",day:"2-digit"}).format(new Date());
}
export function validDate(s:unknown) {
  if(typeof s!=="string" || !/^\d{4}-\d\d-\d\d$/.test(s) || s<todayEC()) return false;
  const d=new Date(s+"T12:00:00Z");
  return Number.isFinite(d.getTime()) && d.toISOString().slice(0,10)===s;
}
const cityOK=(x:unknown): x is string => typeof x==="string" && /^[\p{L}][\p{L}. '’-]{0,69}$/u.test(x.trim());
const slugOK=(x:unknown)=>typeof x==="string" && /^[a-z0-9_-]{1,64}$/.test(x);
export function validBrief(b:Brief): b is WizardInput {
  return !!b && slugOK(b.event_type_slug) && slugOK(b.venue_type_slug) &&
    Number.isInteger(b.guest_count) && b.guest_count!>0 && b.guest_count!<=100000 &&
    Array.isArray(b.activities) && b.activities.length<=20 && b.activities.every(slugOK) &&
    validDate(b.event_date) && cityOK(b.event_city) && Number.isFinite(b.budget_max) && b.budget_max!>0 && b.budget_max!<=10000000;
}
const norm=(s:string)=>s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g,"").replaceAll("_"," ");
const mentions=(s:string,word:string)=>(" "+s.replace(/[^\p{L}\d ]/gu," ")+" ").includes(" "+norm(word)+" ");
export function cleanPatch(raw:Record<string,unknown>, c:Catalogs):Brief {
  const out:Brief={};
  for(const [key,opts] of [["event_type_slug",c.events],["venue_type_slug",c.venues]] as const){
    if(opts.some(o=>o.slug===raw[key])) out[key]=raw[key] as string;
  }
  if(Array.isArray(raw.activities) && raw.activities.length<=20 && raw.activities.every(a=>c.activities.some(o=>o.slug===a))) out.activities=[...new Set<string>(raw.activities)];
  if(cityOK(raw.event_city)) out.event_city=raw.event_city.trim();
  if(validDate(raw.event_date)) out.event_date=String(raw.event_date);
  if(typeof raw.guest_count==="number" && Number.isInteger(raw.guest_count) && raw.guest_count>0 && raw.guest_count<=100000) out.guest_count=raw.guest_count;
  if(typeof raw.budget_max==="number" && Number.isFinite(raw.budget_max) && raw.budget_max>0 && raw.budget_max<=10000000) out.budget_max=raw.budget_max;
  return out;
}
export function parseTurn(message:string, field:Field|undefined,c:Catalogs):Brief {
  const s=norm(message.trim()), raw:Record<string,unknown>={};
  for(const [key,opts] of [["event_type_slug",c.events],["venue_type_slug",c.venues]] as const){
    raw[key]=opts.find(o=>mentions(s,o.label)||mentions(s,o.slug))?.slug;
  }
  if(!raw.venue_type_slug && /aire libre|exterior/.test(s)) raw.venue_type_slug="personalizado";
  const acts=c.activities.filter(o=>mentions(s,o.label)||mentions(s,o.slug));
  if(acts.length || s==="ninguna") raw.activities=acts.map(o=>o.slug);
  const guests=s.match(/\b(\d+)\s*(?:personas|invitados|asistentes|pax)\b/)?.[1] ?? (field==="guest_count" && /^\d+$/.test(s)?s:undefined);
  if(guests) raw.guest_count=Number(guests);
  const budget=s.match(/(?:\$|presupuesto(?: de)?\s*|hasta\s+)\s*(\d+(?:[.,]\d{1,2})?)(?![\d.,]|\s*personas)/)?.[1] ?? (field==="budget_max" && /^\d+(?:[.,]\d{1,2})?$/.test(s)?s:undefined);
  if(budget) raw.budget_max=Number(budget.replace(",","."));
  const d=s.match(/\b(\d{1,2})\/(\d{1,2})\/(\d{4})\b/);
  raw.event_date=d?[d[3],d[2].padStart(2,"0"),d[1].padStart(2,"0")].join("-"):s.match(/\b\d{4}-\d\d-\d\d\b/)?.[0];
  const city=message.match(/\b(?:Loja|Quito|Cuenca|Guayaquil|Manta|Ambato|Machala|Riobamba|Latacunga|Ibarra|Portoviejo|Santo Domingo)\b/i);
  raw.event_city=city?.[0] ?? (field==="event_city" && !acts.length && !raw.venue_type_slug && !raw.event_type_slug?message.trim().replace(/^en\s+/i,""):undefined);
  return cleanPatch(raw,c);
}
