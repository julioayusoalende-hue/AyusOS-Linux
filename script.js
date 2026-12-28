const gallery = [
  {src:'assets/plasma-live.png',title:'Bienvenida a Rolling',desc:'La sesión Live permite probar el sistema antes de instalarlo.',alt:'Pantalla de bienvenida de AyusOS en KDE Plasma Live'},
  {src:'assets/control-center-1.0.png',title:'AyusOS Control Center 1.0',desc:'Doce herramientas para controlar el sistema y el escritorio.',alt:'Centro de control de AyusOS con doce herramientas'},
  {src:'assets/calamares-plasma.png',title:'Instalación con Calamares',desc:'KDE Plasma es el escritorio de AyusOS Rolling.',alt:'Selección de KDE Plasma en el instalador Calamares'},
  {src:'assets/calamares-recorrido.png',title:'AyusOS Software',desc:'El recorrido del instalador presenta el gestor gráfico de aplicaciones.',alt:'Diapositiva de AyusOS Software durante la instalación'}
];
const thumbs=[...document.querySelectorAll('.thumbnail')];
thumbs.forEach(btn=>btn.addEventListener('click',()=>{
  let i=Number(btn.dataset.index), item=gallery[i];
  thumbs.forEach((b,j)=>{b.classList.toggle('active',i===j);b.setAttribute('aria-pressed',String(i===j));});
  let img=document.querySelector('#gallery-current');
  img.src=item.src;img.alt=item.alt;
  let zoom=document.querySelector('#gallery-zoom');zoom.dataset.full=item.src;zoom.dataset.caption=item.title;
  document.querySelector('#gallery-title').textContent=item.title;
  document.querySelector('#gallery-description').textContent=item.desc;
  document.querySelector('#gallery-count').textContent=(i+1)+' / '+gallery.length;
}));
const dialog=document.querySelector('#lightbox');
let previousFocus;
document.querySelectorAll('[data-full]').forEach(btn=>btn.addEventListener('click',()=>{
  previousFocus=btn;
  document.querySelector('#lightbox-image').src=btn.dataset.full;
  document.querySelector('#lightbox-image').alt=btn.dataset.caption;
  document.querySelector('#lightbox-caption').textContent=btn.dataset.caption;
  dialog.showModal();
}));
dialog.querySelector('.close').addEventListener('click',()=>dialog.close());
dialog.addEventListener('click',event=>{if(event.target===dialog)dialog.close();});
dialog.addEventListener('close',()=>previousFocus?.focus());
document.querySelectorAll('.copy').forEach(button=>button.addEventListener('click',async()=>{
  try{await navigator.clipboard.writeText(button.dataset.copy);button.textContent='Copiado';setTimeout(()=>button.textContent='Copiar',1800);}catch{button.textContent='Selecciona el texto';setTimeout(()=>button.textContent='Copiar',2000);}
}));
const toggle=document.querySelector('.nav-toggle'),menu=document.querySelector('#menu');
toggle.addEventListener('click',()=>{let open=menu.classList.toggle('open');toggle.setAttribute('aria-expanded',String(open));toggle.setAttribute('aria-label',open?'Cerrar menú':'Abrir menú');});
menu.querySelectorAll('a').forEach(a=>a.addEventListener('click',()=>{menu.classList.remove('open');toggle.setAttribute('aria-expanded','false');toggle.setAttribute('aria-label','Abrir menú');}));

const sfBadge=document.querySelector('.sourceforge-badge');
if(sfBadge){const image=sfBadge.querySelector('img');const fallback=()=>sfBadge.classList.add('badge-unavailable');image.addEventListener('error',fallback);if(image.complete&&!image.naturalWidth)fallback();}
