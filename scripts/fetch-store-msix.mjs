// CachyWin v44 - scarica dai server Microsoft, senza account, il pacchetto di un'app GRATUITA dello Store (docs/APPS.md).
//   node --use-system-ca scripts/fetch-store-msix.mjs <ID prodotto> <x64|neutral> <file di uscita>
//   es.: node --use-system-ca scripts/fetch-store-msix.mjs 9N949BZL5KM2 x64 FluentInfo_1.26.10.0_x64.msix
// Lo SHA-256 e' confrontato con quello del catalogo pubblico dello Store. I collegamenti scadono dopo poco: per questo la voce
// di appstore-catalog.json porta la pagina dello Store e il file si mette a mano in /root/cachywin-apps.
import fs from 'node:fs'; import crypto from 'node:crypto';
const U='https://fe3.delivery.mp.microsoft.com/ClientWebService/client.asmx';
const [id, arch, out] = process.argv.slice(2);
if (!out) { console.error('uso: fetch-store-msix.mjs <ID prodotto> <arch> <file>'); process.exit(2); }
const env=(act,body,url)=>{const n=new Date(),e=new Date(+n+3e5);return `<s:Envelope xmlns:a="http://www.w3.org/2005/08/addressing" xmlns:s="http://www.w3.org/2003/05/soap-envelope"><s:Header><a:Action s:mustUnderstand="1">http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService/${act}</a:Action><a:MessageID>urn:uuid:${crypto.randomUUID()}</a:MessageID><a:To s:mustUnderstand="1">${url}</a:To><o:Security s:mustUnderstand="1" xmlns:o="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd"><Timestamp xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd"><Created>${n.toISOString()}</Created><Expires>${e.toISOString()}</Expires></Timestamp><wuws:WindowsUpdateTicketsToken wsu:id="ClientMSA" xmlns:wsu="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd" xmlns:wuws="http://schemas.microsoft.com/msus/2014/10/WindowsUpdateAuthorization"><TicketType Name="AAD" Version="1.0" Policy="MBI_SSL"/></wuws:WindowsUpdateTicketsToken></o:Security></s:Header><s:Body>${body}</s:Body></s:Envelope>`};
const dev='E:BranchReadinessLevel=CBB&amp;CurrentBranch=ge_release&amp;OEMModel=Virtual Machine&amp;FlightRing=Retail&amp;AttrDataVer=177&amp;InstallLanguage=en-US&amp;OSUILocale=en-US&amp;InstallationType=Client&amp;OSSkuId=48&amp;App=WU_STORE&amp;ProcessorManufacturer=GenuineIntel&amp;AppVer=10.0.26100.1&amp;OSArchitecture=AMD64&amp;IsFlightingEnabled=0&amp;TelemetryLevel=1&amp;DefaultUserRegion=244&amp;OSVersion=10.0.26100.1&amp;DeviceFamily=Windows.Desktop';
const NS='xmlns="http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService"';
const post=async(act,body,url=U)=>{const r=await fetch(url,{method:'POST',headers:{'content-type':'application/soap+xml; charset=utf-8'},body:env(act,body,url),signal:AbortSignal.timeout(40000)});const t=await r.text();if(!r.ok)throw Error(act+' '+r.status+' '+t.slice(0,400));return t};

const cat = await (await fetch(`https://displaycatalog.mp.microsoft.com/v7.0/products?bigIds=${id}&market=US&languages=en-US`)).json();
const full = cat.Products[0].DisplaySkuAvailabilities.find(s => s.Sku.SkuType === "full");
if (!full.Availabilities.some(a => a.OrderManagementData?.Price?.ListPrice === 0)) throw Error("app a pagamento: non si scarica");
const sku = full.Sku.Properties, pkg = sku.Packages.find(p => p.Architectures.includes(arch));
if (!pkg) throw Error("nessun pacchetto " + arch);
const want = Buffer.from(pkg.Hash, "base64").toString("hex");
 const c=await post('GetCookie',`<GetCookie ${NS}><oldCookie/><lastChange>2015-10-21T17:01:07.1472913Z</lastChange><currentTime>${new Date().toISOString()}</currentTime><protocolVersion>1.40</protocolVersion></GetCookie>`);
 const ck=c.match(/<EncryptedData>(.*?)</)[1],ex=c.match(/<Expiration>(.*?)</)[1];
const ids=[1,2,3,11,19,544,549,2359974,2359977,5169044,8788830,23110993,23110994,54341900,54343656,59830006,59830007,59830008,60484010,62450018,62450019,62450020,66027979,66053150,97657898,98822896,98959022,98959023,98959024,98959025,98959026,104433538,104900364,105489019,117765322,129905029,130040031,132387090,132393049,133399034,138537048,140377312,143747671,158941041,158941042,158941043,158941044,159123858,159130928,164836897,164847386,164848327,164852241,164852246,164852252,164852253];
 const s=await post('SyncUpdates',`<SyncUpdates ${NS}><cookie><Expiration>${ex}</Expiration><EncryptedData>${ck}</EncryptedData></cookie><parameters><ExpressQuery>false</ExpressQuery><InstalledNonLeafUpdateIDs>${ids.map(i=>`<int>${i}</int>`).join('')}</InstalledNonLeafUpdateIDs><OtherCachedUpdateIDs/><SkipSoftwareSync>false</SkipSoftwareSync><NeedTwoGroupOutOfScopeUpdates>true</NeedTwoGroupOutOfScopeUpdates><FilterAppCategoryIds><CategoryIdentifier><Id>${sku.FulfillmentData.WuCategoryId}</Id></CategoryIdentifier></FilterAppCategoryIds><TreatAppCategoryIdsAsInstalled>true</TreatAppCategoryIdsAsInstalled><AlsoPerformRegularSync>false</AlsoPerformRegularSync><ComputerSpec/><ExtendedUpdateInfoParameters><XmlUpdateFragmentTypes><XmlUpdateFragmentType>Extended</XmlUpdateFragmentType><XmlUpdateFragmentType>LocalizedProperties</XmlUpdateFragmentType><XmlUpdateFragmentType>Eula</XmlUpdateFragmentType></XmlUpdateFragmentTypes><Locales><string>en-US</string><string>en</string></Locales></ExtendedUpdateInfoParameters><ClientPreferredLanguages><string>en-US</string></ClientPreferredLanguages><ProductsParameters><SyncCurrentVersionOnly>false</SyncCurrentVersionOnly><DeviceAttributes>${dev}</DeviceAttributes><CallerAttributes>E:Interactive=1&amp;IsSeeker=1&amp;Acquisition=1&amp;SheddingAware=1&amp;Id=Acquisition%3BMicrosoft.WindowsStore_8wekyb3d8bbwe&amp;</CallerAttributes><Products/></ProductsParameters></parameters></SyncUpdates>`);
const d = s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"');
const tag = [...d.matchAll(/<File [^>]*>/g)].map(m => m[0]).find(f => f.includes(`InstallerSpecificIdentifier="${pkg.PackageFullName}"`));
if (!tag) throw Error(pkg.PackageFullName + ": non trovato");
const sha1 = tag.match(/ Digest="([^"]+)"/)[1];
for (const m of d.matchAll(/<UpdateIdentity UpdateID="([^"]+)" RevisionNumber="(\d+)"[^>]*\/?>(?:(?!<UpdateIdentity)[\s\S])*?<SecuredFragment/g)) {
  const x = await post('GetExtendedUpdateInfo2',`<GetExtendedUpdateInfo2 ${NS}><updateIDs><UpdateIdentity><UpdateID>${m[1]}</UpdateID><RevisionNumber>${m[2]}</RevisionNumber></UpdateIdentity></updateIDs><infoTypes><XmlUpdateFragmentType>FileUrl</XmlUpdateFragmentType></infoTypes><deviceAttributes>${dev}</deviceAttributes></GetExtendedUpdateInfo2>`,U+'/secured');
  const hit = [...x.matchAll(/<FileDigest>(.*?)<\/FileDigest><Url>(.*?)<\/Url>/g)].find(l => l[1] === sha1);
  if (!hit) continue;
  const b = Buffer.from(await (await fetch(hit[2].replace(/&amp;/g, "&"))).arrayBuffer());
  const h = crypto.createHash("sha256").update(b).digest("hex");
  if (h !== want) throw Error("SHA-256 diverso: " + h);
  fs.writeFileSync(out, b); console.log(pkg.PackageFullName, b.length, h); process.exit(0);
}
throw Error("nessun collegamento per " + pkg.PackageFullName);
