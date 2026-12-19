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
- ગ્રાહકની જરૂરી ડોક્યુમેન્ટ માહિતી સર્વિસ કાર્ડમાં દેખાય છે; ગ્રાહક ડોક્યુમેન્ટ WhatsApp પર મોકલે છે.
- વેબસાઇટ પર જૂનું ઓનલાઇન બુકિંગ ફોર્મ અને બ્રાઉઝરથી ડોક્યુમેન્ટ અપલોડ દૂર કરેલ છે.
- Supabaseમાં જૂના બુકિંગ અને પેમેન્ટ રેકોર્ડ્સ ડેટા જાળવણી માટે રાખવામાં આવ્યા છે. જૂના payment RPC access અગાઉથી revoke કરેલા છે; આ ફેરફારથી જૂના રેકોર્ડ્સ ડિલીટ થતા નથી.

## ગ્રાહક પ્રક્રિયા
1. WhatsApp પર સર્વિસ વિશે મેસેજ કરે.
2. જરૂરી ડોક્યુમેન્ટ WhatsApp પર મોકલે.
3. ચાર્જ અને પેમેન્ટની વિગતો WhatsApp પર કન્ફર્મ થાય.
4. કામ પૂર્ણ થયા પછી ગ્રાહકને જાણ થાય.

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
