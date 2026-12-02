"use client";
import {useEffect,useRef,useState} from "react";
import Link from "next/link";
import {ArrowUp, ArrowUpRight, AudioLines} from "lucide-react";
import {ArtRiderMark} from "@/components/layout/ArtRiderLogo";
import {fields,nextField,parseTurn,questions,validBrief,type Brief,type Catalogs} from "@/lib/advisoryConversation";
import {interpretMessage} from "@/services/advisoryLanguage";
import {submitAdvisoryRequest,getAdvisoryRequest} from "@/services/advisoryService";
import ProposalView from "./resultado/ProposalView";
import styles from "./chat.module.css";

type Message={who:"bot"|"user";text:string};
const greeting:Message={who:"bot",text:"Hola, cuéntame qué estás organizando. ¿Qué tipo de evento tienes en mente y para cuántas personas?"};
const labels=["Evento","Asistentes","Espacio","Actividades","Ciudad","Fecha","Presupuesto"];
type Results=Awaited<ReturnType<typeof getAdvisoryRequest>>;

function Bubble({message,writing=false}:{message:Message;writing?:boolean}){
  const [shown,setShown]=useState(message.who==="bot"&&!writing?0:message.text.length);
  useEffect(()=>{
    if(message.who!=="bot" || writing) return;
    const reduced=window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let n=0;
    const timer=window.setInterval(()=>{
      n=reduced?message.text.length:Math.min(message.text.length,n+5);
      setShown(n);
      if(n===message.text.length) window.clearInterval(timer);
    },24);
    return ()=>window.clearInterval(timer);
  },[message.text,message.who,writing]);
  return <div className={message.who==="bot"?styles.bot:styles.user}>
    {message.who==="bot" && <span aria-hidden="true" className={writing || shown<message.text.length?styles.listening:styles.avatar}><ArtRiderMark className={styles.mark}/></span>}
    <p className={styles.copy}><span aria-hidden="true" className={styles.measure}>{message.text}</span><span className="sr-only">{message.text}</span><span aria-hidden="true">{message.text.slice(0,shown)}</span></p>
  </div>;
}

export default function AdvisoryChat({catalogs,useModel}:{catalogs:Catalogs;useModel:boolean}){
  const [brief,setBrief]=useState<Brief>({});
  const [messages,setMessages]=useState<Message[]>([greeting]);
  const [draft,setDraft]=useState("");
  const [busy,setBusy]=useState(false);
  const [results,setResults]=useState<Results|null>(null);
  const [error,setError]=useState("");
  const lock=useRef(false), thread=useRef<HTMLDivElement>(null);
  const field=nextField(brief);
  const completed=fields.filter(k=>brief[k]!==undefined).length;
  const options=field==="event_type_slug"?catalogs.events:field==="venue_type_slug"?catalogs.venues:field==="activities"?[...catalogs.activities,{slug:"ninguna",label:"Ninguna"}]:[];
  useEffect(()=>{const el=thread.current;if(el) el.scrollTop=el.scrollHeight},[messages,busy]);
  const reply=(text:string)=>setMessages(m=>[...m,{who:"bot",text}]);
  async function turn(value:string){
    const text=value.trim().slice(0,600); if(!text || lock.current)return;
    lock.current=true;setBusy(true);setDraft("");setError("");setMessages(m=>[...m,{who:"user",text}]);
    try{
      const local=parseTurn(text,field,catalogs);
      const extracted=useModel?await interpretMessage(text,field??null):{};
      const patch={...local,...extracted};
      if (/\b(?:\d{1,2}\/\d{1,2}\/\d{4}|\d{4}-\d\d-\d\d)\b/.test(text) && !patch.event_date) {
        setBrief(prev=>({...prev,...patch,event_date:undefined}));setResults(null);
        reply("Esa fecha no es válida o ya pasó. ¿Qué fecha futura quieres consultar?");return;
      }
      if(!Object.keys(patch).length){reply("No pude identificar ese dato. "+(field?questions[field]:"Indícame qué fecha, ciudad o presupuesto quieres cambiar."));return}
      const b={...brief,...patch};setBrief(b);setResults(null);
      const missing=nextField(b);
      reply(missing?questions[missing]:"Ya tengo tu ficha. Revisa los datos y pulsa Buscar propuestas. También puedes corregirme aquí.");
    }catch{setError("No pude interpretar el mensaje. Inténtalo otra vez.");setDraft(text)}
    finally{lock.current=false;setBusy(false)}
  }
  async function quote(){
    if(lock.current || !validBrief(brief))return;
    lock.current=true;setBusy(true);setError("");
    try{
      const res=await submitAdvisoryRequest(brief);
      if(!res.success || !res.requestId){setError(res.error||"No se pudo cotizar.");return}
      const data=await getAdvisoryRequest(res.requestId);
      if(!data.success){setError("No se pudo cargar la cotización.");return}
      setResults(data);
      reply(data.proposals?.length?"Encontré opciones disponibles dentro de tu presupuesto, incluido el servicio ArtRider. Revisa los equipos de cada plan: las actividades sin equipo listado no están incluidas.":"No encontré una combinación disponible con estos datos. Podemos cambiar la fecha, ciudad o presupuesto.");
    }catch{setError("No pudimos verificar el catálogo. Reintenta en unos momentos.")}
    finally{lock.current=false;setBusy(false)}
  }
  function display(k:typeof fields[number]){
    const v=brief[k];
    if(v===undefined)return "Pendiente";
    if(Array.isArray(v))return v.map(a=>catalogs.activities.find(o=>o.slug===a)?.label??a).join(", ")||"Ninguna";
    return k==="budget_max"?"$"+v:k==="event_type_slug"||k==="venue_type_slug"?[...catalogs.events,...catalogs.venues].find(o=>o.slug===v)?.label??v:v;
  }
  return <main className={styles.page}>
    <div className={styles.wrap}>
      <header className={styles.header}><div><h1>Cotiza tu evento gratis</h1><p>Sonido e iluminación para tu evento, con ArtRider Advisory.</p></div><Link href="/cotizar?modo=formulario">Usar formulario <ArrowUpRight size={16}/></Link></header>
      {!catalogs.events.length && <p role="alert" className="mb-4 rounded-xl bg-white p-4">No pudimos cargar los tipos de evento. Recarga la página para volver a consultar el catálogo.</p>}
      <div className={styles.shell}><section className={styles.chat} aria-label="Conversación de cotización">
        <div className={styles.chatTitle}><AudioLines size={19}/> ArtRider Advisory</div>
        <div role="log" aria-live="polite" ref={thread} className={styles.thread}>
          {messages.map((m,i)=><Bubble key={i} message={m}/>)}
          {busy && <Bubble writing message={{who:"bot",text:"Un momento…"}}/>}
        </div>
        <div className={styles.controls}>
          {options.length>0 && <div className={styles.options}>{options.map(o=><button key={o.slug} disabled={busy} onClick={()=>turn(o.label)}>{o.label}</button>)}</div>}
          <form onSubmit={e=>{e.preventDefault();turn(draft)}}><input aria-label="Mensaje para ArtRider" maxLength={600} placeholder="Escribe a ArtRider…" value={draft} onChange={e=>setDraft(e.target.value)}/><button aria-label="Enviar mensaje" disabled={busy||!draft.trim()}><ArrowUp size={21}/></button></form>
          {error && <p role="alert">{error} {error==="Usuario no autenticado" && <Link href="/login" target="_blank" rel="noopener" className="underline">Inicia sesión en otra pestaña y vuelve a buscar.</Link>}</p>}
        </div>
      </section><aside className={styles.facts}><h2>Tu evento</h2><span>{completed} de 7 datos</span><progress value={completed} max={7}/>
        <dl>{fields.map((k,i)=><div key={k}><dt>{labels[i]}</dt><dd>{display(k)}</dd></div>)}</dl>
        {!field && !results && <button className={styles.quote} disabled={busy} onClick={quote}>Buscar propuestas</button>}
        {results?.proposals?.length>0 && <a href="#planes">Ver propuestas ↓</a>}
      </aside></div>
      {!!results?.proposals?.length && <section id="planes" className={styles.plans}><ProposalView request={results.request} proposals={results.proposals}/></section>}
    </div>
  </main>
}
