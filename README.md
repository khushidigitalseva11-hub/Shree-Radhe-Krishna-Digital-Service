# શ્રી રાધે કૃષ્ણ ડિજિટલ સર્વિસ — WhatsApp Enquiry Website

## મુખ્ય ફાઇલો
- `index.html`: ગુજરાતી વેબસાઇટ, સર્વિસ માહિતી, જરૂરી ડોક્યુમેન્ટ્સ અને WhatsApp પૂછપરછ.
- `data.json`: સર્વિસ નામ, કેટેગરી, જરૂરી ડોક્યુમેન્ટ્સ અને PVC કાર્ડની માહિતી. તેમાં જાહેર ચાર્જ નથી.
- `admin/index.html`: Admin login, જૂના બુકિંગ અને ગ્રાહક દસ્તાવેજોનું મેનેજમેન્ટ.
- `admin/services.html`: Admin-only સર્વિસ યાદી, ડોક્યુમેન્ટ્સ, કેટેગરી અને ઉપલબ્ધતા મેનેજમેન્ટ. અહીં જાહેર ચાર્જ દર્શાવવામાં આવતો નથી.
- `terms.html`, `refund-policy.html`, `contact.html`: નીતિ અને સંપર્ક માહિતી.
- `sentry-init.js`: Sentry error monitoring.

## હાલની વ્યવસ્થા
- Hosting: GitHub Pages.
- Frontend: HTML, CSS અને JavaScript.
- સર્વિસ માહિતી: data.json સાથે Supabase services catalogue.
- ગ્રાહક પૂછપરછ અને બુકિંગ: WhatsApp નંબર 918511566026 પર.
- વેબસાઇટ પર ભાવ/ચાર્જની યાદી, QR કોડ અથવા ઓનલાઇન પેમેન્ટ ફોર્મ નથી.
- ગ્રાહક સર્વિસ, તારીખ અને સમય પસંદ કરીને એપોઇન્ટમેન્ટ વેબસાઇટ પર જ બુક કરે છે; બુકિંગ Supabaseમાં નોંધાય છે.
- બુકિંગ થયા પછી ગ્રાહક જરૂરી દસ્તાવેજ વેબસાઇટ પર સુરક્ષિત રીતે અપલોડ કરી શકે છે અથવા WhatsApp પર મોકલી શકે છે.
- ચાર્જ અને પેમેન્ટની વિગતો WhatsApp પર કન્ફર્મ થાય છે; વેબસાઇટ પર ભાવ, UPI QR કે ઓનલાઇન પેમેન્ટ નથી.
- Supabaseમાં જૂના બુકિંગ અને પેમેન્ટ રેકોર્ડ્સ ડેટા જાળવણી માટે રાખવામાં આવ્યા છે. જૂના payment RPC access અગાઉથી revoke કરેલા છે; આ ફેરફારથી જૂના રેકોર્ડ્સ ડિલીટ થતા નથી.

## ગ્રાહક પ્રક્રિયા
1. ગ્રાહક વેબસાઇટ પર સર્વિસ પસંદ કરે અને જરૂરી માહિતી વાંચે.
2. સામાન્ય સેવાઓ માટે ગ્રાહક તારીખ અને સમય પસંદ કરીને એપોઇન્ટમેન્ટ નોંધાવે; બુકિંગ Supabaseમાં નોંધાય છે.
3. PVC કાર્ડ માટે PDF તૈયાર હોય તો ગ્રાહક એપોઇન્ટમેન્ટ વગર WhatsApp પર ઓર્ડર મોકલે અને PDF ફાઇલ જોડે.
4. PVC કાર્ડ માટે હાર્ડ કોપી તૈયાર હોય તો ગ્રાહક એપોઇન્ટમેન્ટ વગર WhatsApp પર વિનંતી મોકલે અને હાર્ડ કોપી સેન્ટર પર લાવે.
5. PDF ડાઉનલોડ કરાવવી હોય ત્યારે જ PVC ગ્રાહક તારીખ અને સમય સાથે એપોઇન્ટમેન્ટ નોંધાવે.
6. ચાર્જ અને પેમેન્ટની વિગતો WhatsApp પર કન્ફર્મ થાય; કામ પૂર્ણ થયા પછી ગ્રાહકને જાણ થાય.

## સુરક્ષા
- Admin pages `is_admin()` દ્વારા અધિકૃતતા ચકાસે છે.
- ગ્રાહક માટે Supabase service-role અથવા secret key ક્યારેય બ્રાઉઝર કોડમાં મૂકવી નહીં.
- જાહેર Supabase publishable key RLS અને server-side function checks સાથે જ વાપરવી.

## ચકાસણી
1. તમામ SPA પેજ અને મોબાઇલ નેવિગેશન ખોલો.
2. કોઈ ભાવ, ₹ ચિહ્ન, fee/ફી લખાણ, QR અથવા online payment UI બાકી નથી તેની તપાસ કરો.
3. દરેક સર્વિસ, PVC કાર્ડ, schemes અને online forms પરના WhatsApp બટન 918511566026 પર ખુલે છે તેની તપાસ કરો.
4. Admin login અને service catalogue management ચકાસો.
5. GitHub Pages deployment સફળ થયા પછી લાઇવ મોબાઇલ બ્રાઉઝરથી પુનઃચકાસણી કરો.


## PVC ઓર્ડર મેનેજમેન્ટ
- PDF તૈયાર હોય અથવા હાર્ડ કોપી હોય તો ગ્રાહક PVC ઓર્ડર ફોર્મ ભરીને Supabaseમાં ઓર્ડર નોંધાવે અને WhatsApp પર ઓર્ડર મેસેજ મોકલે.
- PDF ડાઉનલોડ માટે મદદ જોઈએ ત્યારે જ સામાન્ય Appointment બુકિંગ થાય છે.
- PVC ઓર્ડર માટે Quantity (1–50), Pickup / Courier પસંદગી અને Courier સરનામું, શહેર તથા પિનકોડ નોંધાય છે.
- Admin Dashboard માંથી **PVC ઓર્ડર** ખોલીને સ્થિતિ, કુરિયર કંપની, ટ્રેકિંગ નંબર અને આંતરિક નોંધ અપડેટ કરી શકાય છે.
- Database schema/RPC: `supabase/pvc-order-tracking.sql`; PVC sample gallery flag: `supabase/pvc-sample-gallery-flag.sql`.

## PVC Sample Gallery
- Admin → Promotions માં ફોટો / વિડિયો ઉમેરો અને “PVC કાર્ડના નમૂના ગેલેરીમાં પણ બતાવો” પસંદ કરો.
- સક્રિય અને તારીખની અંદર આવેલા gallery samples Homepage પર દેખાશે.
- ફક્ત સેન્ટરના વાસ્તવિક નમૂનાના ફોટા ઉમેરવા; stock અથવા ખોટા customer review images ન ઉમેરવા.

## Privacy and SEO
- ગ્રાહક ડેટા ઉપયોગ અંગે `privacy-policy.html` પ્રકાશિત છે.
- `sitemap.xml` અને `robots.txt` જાહેર પેજ માટે ઉપલબ્ધ છે; Admin path robots દ્વારા disallow છે.
- Google Search Consoleમાં domain property verify કરીને `https://srkdigital.online/sitemap.xml` submit કરવાનું બાકી છે.


## Government Updates Portal
- Public page: `government-updates.html` — only approved and non-expired items are visible.
- Admin review: `admin/government-updates.html` — requires existing Supabase Admin login; supports manual submissions, source registry, RSS/Atom and official HTML notice-page monitoring, review, approve, reject, edit and unpublish.
- Database: `public.government_updates` and `public.government_update_sources`, with RLS and explicit grants.
- Collector: Supabase Edge Function `gov-update-collector`; reads active same-domain RSS/Atom feeds or public HTML notice pages and saves detected entries as Pending. It never auto-publishes. HTML monitoring only captures links whose text or URL matches recruitment / exam notice keywords; JavaScript-only pages may not expose links to this collector.
- Current recruitment monitor URLs: OJAS `https://ojas.gujarat.gov.in/`, GPSC `https://gpsc.gujarat.gov.in/`, and GSSSB `https://gsssb.gujarat.gov.in/`. These official pages are registered as active monitors; the latest live fetch test from the Supabase Edge environment timed out for all three. Check the Admin source status and collector logs before treating the monitor as operational.
- OJAS also has a published APISetu collection for upcoming/live advertisement and exam details. Consumption requires API Setu consumer registration, API subscription and provider approval/credentials; no credentials are stored in this repository. GSSSB's public tender clarification says API access for OJAS/iASS integrations is provided to the selected bidder, not as a documented anonymous public endpoint.
- A protected Supabase Cron job invokes the collector every 6 hours. It reads only active sources with a configured official feed or notice-page URL. The PIB official RSS is active; its latest test fetched successfully but found no new entries.
- Every item must include its official source URL. Admin approval requires a verification note; review eligibility, dates and official notice before publishing.
