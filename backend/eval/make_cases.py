"""Builds eval/cases.csv: 150 labelled patient cases for the AI accuracy test.

Each case is written the way a patient in Pakistan would type it (English or Roman Urdu), with the
disease a doctor would expect, the words that count as a correct answer, the right doctor and
whether it is an emergency. Run:  python eval/make_cases.py
"""
import csv
from pathlib import Path

# (expected disease, accepted words in the AI's cause name, expected doctor, emergency?,
#  [(symptoms, age, sex, duration, severity, extra details for follow-up questions), ...])
G = "General Physician"
CASES = [
    ("Dengue fever", "dengue", G, False, [
        ("High fever for 3 days, severe body pain and pain behind my eyes, red rash on arms", 26, "male", "3 days", 7,
         "Living in Lahore, monsoon season, many mosquitoes at home. No bleeding."),
        ("Tez bukhar 102, jism aur jorron mein bohat dard, aankhon ke peeche dard", 34, "female", "2 days", 7,
         "Ghar ke paas pani khara hai, machar bohat hain. Koi bleeding nahi."),
        ("fever with severe headache and bone breaking body ache, rash appeared today", 19, "male", "4 days", 6,
         "Platelets not checked yet. Dengue cases in my area."),
    ]),
    ("Malaria", "malaria", G, False, [
        ("Fever comes with shivering and chills, then heavy sweating, happening every other day", 30, "male", "5 days", 6,
         "Travelled to rural Sindh 2 weeks ago, slept without a net."),
        ("Bari ka bukhar, pehle sardi lag kar kapkapi, phir paseena, sir dard", 42, "male", "1 week", 6,
         "Kheton mein kaam karta hoon, machar bohat."),
        ("cycles of fever with rigors and sweating, headache and vomiting", 25, "female", "4 days", 6,
         "Returned from a village in Balochistan, malaria is common there."),
    ]),
    ("Typhoid (enteric fever)", "typhoid|enteric", G, False, [
        ("Fever getting higher every day for a week, stomach pain, constipation, no appetite", 22, "male", "7 days", 6,
         "Eat outside food daily, drink tap water."),
        ("Roz bukhar barhta ja raha hai, pait mein dard, bhook nahi lagti, kamzori", 17, "female", "6 days", 6,
         "Bahar ka khana aur pani piya tha."),
        ("step-ladder fever 103 at night, headache, abdominal discomfort, loose stools", 28, "male", "8 days", 7,
         "Hostel food, unsafe water. Fever not settling with paracetamol."),
    ]),
    ("Viral fever / Influenza (flu)", "flu|influenza|viral fever|viral infection|viral illness", G, False, [
        ("Sudden fever, body aches, sore throat, dry cough and tiredness", 32, "female", "2 days", 5,
         "Others in the office have the same. No breathing difficulty."),
        ("Bukhar, badan dard, gala kharab aur khansi, thakawat", 40, "male", "2 days", 5,
         "Ghar mein sab ko ho raha hai. Saans theek hai."),
        ("fever with chills, muscle aches all over, headache, runny nose since yesterday", 27, "male", "1 day", 5,
         "Winter season, flu going around."),
    ]),
    ("Common cold", "common cold|cold|upper respiratory|urti|rhinitis", G, False, [
        ("Runny nose, sneezing, mild sore throat, no fever", 24, "female", "2 days", 3,
         "Otherwise fine, eating well."),
        ("Naak beh rahi hai, cheenkein, halka gala kharab, bukhar nahi", 35, "male", "3 days", 2,
         "Mausam badla hai."),
        ("blocked nose and sneezing with a mild cough", 29, "male", "2 days", 3, "No fever, no body pain."),
    ]),
    ("Pneumonia", "pneumonia|chest infection|lower respiratory", "Pulmonologist", False, [
        ("Fever with cough bringing yellow green phlegm, chest pain when breathing deeply", 55, "male", "4 days", 7,
         "Slightly short of breath on walking, smoker."),
        ("Tez bukhar, balgham wali khansi, saans lete hue seene mein dard", 62, "female", "5 days", 7,
         "Thora saans phoolta hai chalne par."),
        ("productive cough with rust coloured sputum, high fever, chills, pain on right side of chest", 45, "male", "3 days", 7,
         "Breathing a bit fast. No known lung disease."),
    ]),
    ("Tuberculosis (TB)", "tuberculosis|tb", "Pulmonologist", False, [
        ("Cough for more than 3 weeks, weight loss, night sweats and evening fever", 35, "male", "1 month", 5,
         "A neighbour had TB last year. Sometimes blood streaks in sputum."),
        ("3 hafte se zyada khansi, raat ko paseena, wazan kam ho gaya, shaam ko bukhar", 28, "female", "5 weeks", 5,
         "Bhook kam, kamzori."),
        ("chronic cough 2 months, losing weight, no appetite, low grade fever at night", 48, "male", "2 months", 5,
         "Lives in a crowded house. Has not been tested."),
    ]),
    ("Asthma", "asthma|reactive airway", "Pulmonologist", False, [
        ("Wheezing and chest tightness at night and with dust, cough, mild shortness of breath", 21, "female", "2 weeks", 5,
         "Childhood allergies. Can talk normally. Gets worse with cold air."),
        ("Raat ko seene se seeti ki awaz, saans thora phoolta hai, dhool se barh jata hai", 30, "male", "1 month", 5,
         "Bachpan se allergy hai."),
        ("recurrent episodes of wheeze and breathlessness after exercise, dry cough at night", 16, "male", "3 months", 4,
         "Family history of asthma. Speaking full sentences."),
    ]),
    ("COPD (chronic bronchitis)", "copd|chronic bronchitis|emphysema|chronic obstructive", "Pulmonologist", False, [
        ("Long term smoker, daily cough with phlegm every morning, breathless walking up stairs", 63, "male", "2 years", 5,
         "Smoked 30 years. Worse in winter."),
        ("Saalon se cigarette peeta hoon, subah balgham wali khansi, seerhiyan chadhne se saans phoolti hai", 67, "male", "years", 5,
         "Sardiyon mein zyada."),
        ("chronic productive cough and slowly worsening breathlessness, ex smoker", 70, "female", "3 years", 5,
         "Used chulha (wood fire) for cooking for many years."),
    ]),
    ("Gastroenteritis / Diarrhoea", "gastroenteritis|diarrh|food poisoning|stomach flu|gastro", G, False, [
        ("Loose watery motions 6 times today with vomiting and stomach cramps after eating outside", 27, "male", "1 day", 5,
         "Can drink fluids. Passing urine normally. No blood in stool."),
        ("Dast aur ulti, pait mein marorr, kal shaadi ka khana khaya tha", 35, "female", "1 day", 5,
         "Pani pee sakti hoon, khoon nahi aa raha."),
        ("diarrhoea and nausea since last night, mild fever, crampy tummy pain", 22, "female", "1 day", 4,
         "Ate street food. No blood. Drinking ORS."),
    ]),
    ("Gastritis / Peptic ulcer", "gastritis|ulcer|peptic|dyspepsia", "Gastroenterologist", False, [
        ("Burning pain in upper stomach, worse when empty, better after eating, bloating", 38, "male", "3 weeks", 5,
         "Takes painkillers for back pain often. No black stools."),
        ("Pait ke upar jalan, khaali pait dard barhta hai, khatti dakaarein", 45, "female", "1 month", 5,
         "Dard ki goliyan zyada leti hoon. Kala paakhana nahi."),
        ("gnawing epigastric pain at night, nausea, early fullness", 50, "male", "2 weeks", 5,
         "Smoker, drinks a lot of tea. No vomiting blood."),
    ]),
    ("Acid reflux (GERD)", "gerd|reflux|heartburn|acid", "Gastroenterologist", False, [
        ("Burning feeling in chest after meals and when lying down, sour taste in mouth", 36, "male", "2 months", 4,
         "Worse after spicy and oily food. No pain on exertion."),
        ("Khane ke baad seene mein jalan, lait kar khatta pani munh mein aata hai", 41, "female", "6 weeks", 4,
         "Tezabiyat purani hai, chalne se dard nahi hota."),
        ("heartburn most nights, regurgitation of acid, dry cough at night", 33, "male", "3 months", 4,
         "Eats late dinner, overweight."),
    ]),
    ("Hepatitis A / E (jaundice)", "hepatitis a|hepatitis e|viral hepatitis|jaundice|hepatitis", "Gastroenterologist", False, [
        ("Yellow eyes and dark urine, nausea, no appetite, mild fever last week", 19, "male", "5 days", 5,
         "Drank water from a roadside stall. No confusion, no bleeding."),
        ("Aankhein peeli, peshab ka rang gehra, ulti jaisa dil, bhook bilkul nahi", 12, "female", "1 week", 5,
         "Mohalle mein aur bachon ko bhi yarqan hua."),
        ("jaundice with tiredness and pain under right ribs, pale stools", 24, "female", "1 week", 5,
         "Recent outbreak in area, contaminated water supply."),
    ]),
    ("Hepatitis B / C", "hepatitis b|hepatitis c|hep b|hep c|chronic hepatitis|hepatitis", "Gastroenterologist", False, [
        ("Blood test showed hepatitis C antibody positive, feeling tired, mild pain right side", 44, "male", "2 months", 4,
         "Had injections from a local clinic in the past. No jaundice now."),
        ("Kala yarqan ka test positive aaya, thakawat rehti hai", 39, "female", "3 months", 4,
         "Pehle dental treatment aur drip lagwai thi."),
        ("HBsAg positive found during blood donation screening, no symptoms", 30, "male", "1 week", 2,
         "Wants to know what to do next."),
    ]),
    ("Irritable bowel syndrome (IBS)", "ibs|irritable bowel", "Gastroenterologist", False, [
        ("For many months stomach cramps that get better after passing stool, alternating diarrhoea and constipation, bloating",
         28, "female", "6 months", 4, "Worse with stress. No weight loss, no blood."),
        ("Mahinon se pait mein marorr, kabhi qabz kabhi dast, gas, paakhane ke baad araam", 32, "male", "8 months", 4,
         "Tension mein zyada. Wazan kam nahi hua."),
        ("chronic bloating and abdominal discomfort related to bowel movements, mucus in stool, no bleeding",
         26, "female", "1 year", 4, "Tests were normal before."),
    ]),
    ("Appendicitis", "appendic", "General Surgeon", False, [
        ("Pain started around the belly button and moved to lower right side, fever, vomiting, can't walk straight",
         20, "male", "1 day", 8, "Pain worse when coughing or moving. No diarrhoea."),
        ("Naaf ke paas dard shuru hua phir neeche daayein taraf aa gaya, ulti, halka bukhar", 16, "female", "18 hours", 8,
         "Chalne aur khansne se dard barhta hai."),
        ("right lower abdominal pain getting worse, loss of appetite, nausea, low fever", 25, "male", "1 day", 7,
         "Pressing on right lower side hurts a lot."),
    ]),
    ("Gallstones", "gallstone|biliary colic|cholecystitis|gallbladder", "General Surgeon", False, [
        ("Severe pain in upper right abdomen after oily food, going to right shoulder, nausea", 45, "female", "2 days", 7,
         "Overweight, similar pain twice before. No yellow eyes."),
        ("Ghee wala khana khane ke baad daayein taraf pasliyon ke neeche shadeed dard, ulti", 50, "female", "1 day", 7,
         "Pehle bhi aisa hua, ultrasound nahi karwaya."),
        ("episodes of right upper quadrant colicky pain after fatty meals lasting hours", 38, "female", "3 months", 6,
         "No fever, no jaundice."),
    ]),
    ("Kidney stones", "kidney stone|renal stone|renal colic|urolithiasis|nephrolithiasis|ureteric", "Urologist", False, [
        ("Severe pain in left side of back going down to groin, comes in waves, blood in urine", 35, "male", "6 hours", 9,
         "Drinks little water, works in the heat. No fever."),
        ("Kamar ke ek taraf shadeed dard jo neeche jaangh ki taraf jata hai, peshab mein khoon", 42, "male", "1 day", 9,
         "Garmi mein kaam, pani kam peeta hoon. Bukhar nahi."),
        ("colicky flank pain with nausea, pink urine, restless with pain", 30, "female", "8 hours", 8,
         "Had a stone 2 years ago."),
    ]),
    ("Urinary tract infection (UTI)", "urinary tract|uti|cystitis|bladder infection|urine infection", G, False, [
        ("Burning while passing urine, going very often, lower tummy pain", 26, "female", "2 days", 5,
         "No fever, no back pain, not pregnant."),
        ("Peshab mein jalan, baar baar peshab aata hai, neeche pait mein dard", 33, "female", "3 days", 5,
         "Bukhar nahi, kamar dard nahi."),
        ("painful urination with cloudy smelly urine and urgency", 45, "female", "2 days", 4,
         "Diabetic. No fever or vomiting."),
    ]),
    ("Type 2 diabetes", "diabetes|hyperglyc", "Endocrinologist", False, [
        ("Very thirsty all the time, passing urine a lot at night, losing weight, tired", 48, "male", "2 months", 4,
         "Father and mother both diabetic. Random sugar at pharmacy was 260."),
        ("Bohat pyaas lagti hai, raat ko baar baar peshab, wazan kam ho raha hai, thakawat", 52, "female", "3 months", 4,
         "Ghar mein sab ko sugar hai."),
        ("frequent urination, increased thirst, blurry vision and slow healing cut on foot", 55, "male", "2 months", 5,
         "Overweight, never tested sugar."),
    ]),
    ("High blood pressure (hypertension)", "hypertension|high blood pressure|blood pressure", "Cardiologist", False, [
        ("Headache at back of head in mornings, BP measured 160/100 at pharmacy twice", 50, "male", "2 weeks", 4,
         "No chest pain, no weakness. Eats a lot of salt."),
        ("Subah sir ke peeche dard, BP check kiya 150/95, chakkar", 46, "female", "1 month", 4,
         "Seene mein dard nahi, koi kamzori nahi."),
        ("readings of 155/98 and 158/102 on home machine, occasional headache", 58, "male", "3 weeks", 3,
         "Overweight, smoker. Otherwise fine."),
    ]),
    ("Migraine", "migraine", "Neurologist", False, [
        ("Throbbing headache on one side with nausea, light hurts my eyes, lasts many hours, happens monthly",
         27, "female", "1 day", 7, "Since teenage years. Sometimes see zigzag lines before. No weakness."),
        ("Aadhe sar mein dhakdhak dard, roshni aur awaz se takleef, ulti jaisa dil", 31, "female", "1 day", 7,
         "Pehle bhi hota hai, period ke dinon mein zyada."),
        ("recurrent one sided pulsating headaches with vomiting, need dark room", 22, "male", "2 days", 7,
         "Mother has migraine. No fever, no stiff neck."),
    ]),
    ("Tension-type headache", "tension|stress headache", G, False, [
        ("Tight band-like pressure around my head in the evenings, worse with stress at work", 34, "male", "2 weeks", 4,
         "Long hours on computer, poor sleep. No nausea, no vision change."),
        ("Poore sar mein dabao jaisa dard, kaam ki tension se barhta hai", 29, "female", "1 week", 4,
         "Neend kam, mobile zyada. Ulti nahi."),
        ("dull headache both sides of forehead and neck stiffness from posture", 40, "male", "3 weeks", 3,
         "Desk job, stressed. Gets better with rest."),
    ]),
    ("Sinusitis", "sinusitis|sinus", "ENT Specialist", False, [
        ("Blocked nose with thick yellow discharge, pain and pressure over cheeks and forehead, worse bending",
         33, "female", "12 days", 5, "Started after a cold. Mild fever."),
        ("Naak band, peela balgham, gaalon aur maathe par dabao wala dard, jhukne se barhta hai", 38, "male", "2 weeks", 5,
         "Zukam ke baad shuru hua."),
        ("facial pain under eyes, post nasal drip, reduced smell", 28, "female", "3 weeks", 4, "History of allergies."),
    ]),
    ("Tonsillitis / Sore throat", "tonsillitis|pharyngitis|sore throat|strep|throat infection", "ENT Specialist", False, [
        ("Very painful throat, hard to swallow, fever, swollen tonsils with white spots", 15, "male", "2 days", 6,
         "No cough. Can drink water."),
        ("Gala bohat kharab, nigalne mein dard, bukhar, tonsils sooje hue", 22, "female", "3 days", 6,
         "Khansi nahi. Pani pee sakti hoon."),
        ("sore throat with fever and tender lumps in neck", 10, "female", "2 days", 6, "Breathing fine, drinking."),
    ]),
    ("Ear infection (otitis media)", "otitis|ear infection", "ENT Specialist", False, [
        ("Ear pain in right ear with fever after a cold, feels blocked, hearing less", 6, "male", "2 days", 6,
         "Child pulls at ear. No discharge."),
        ("Kaan mein dard aur bukhar, zukam ke baad, sunai kam de raha hai", 8, "female", "2 days", 6,
         "Kaan se pani nahi aa raha."),
        ("earache with fever and fluid coming out of the ear", 30, "male", "3 days", 5, "Swims often."),
    ]),
    ("Conjunctivitis (pink eye)", "conjunctivitis|pink eye", "Eye Specialist", False, [
        ("Both eyes red, sticky discharge in the morning, gritty feeling, vision normal", 12, "male", "2 days", 3,
         "Classmates have the same."),
        ("Aankhein laal, subah chipak jati hain, khujli, nazar theek", 25, "female", "2 days", 3,
         "Ghar mein bhai ko bhi hai."),
        ("red watery itchy eye with crusting of eyelashes", 35, "male", "3 days", 3, "No eye pain, no injury."),
    ]),
    ("Iron-deficiency anaemia", "anaemia|anemia|iron deficiency", G, False, [
        ("Always tired, pale face, breathless on stairs, heavy periods, hair falling", 29, "female", "3 months", 4,
         "Eats little meat. Periods are heavy for 7 days."),
        ("Har waqt thakawat, chehra peela, seerhiyan chadhne se saans phoolta hai", 24, "female", "2 months", 4,
         "Period zyada aata hai, gosht kam khati hoon."),
        ("fatigue, dizziness, craving to eat clay or ice, brittle nails", 19, "female", "4 months", 4,
         "Pregnant? No. Hb never checked."),
    ]),
    ("Hypothyroidism", "hypothyroid|underactive thyroid|thyroid", "Endocrinologist", False, [
        ("Weight gain, always feeling cold, constipation, dry skin, very tired and slow", 40, "female", "6 months", 4,
         "Hair thinning, periods heavier. Neck slightly swollen."),
        ("Wazan barh raha hai, sardi zyada lagti hai, qabz, jild khushk, susti", 36, "female", "5 months", 4,
         "Gardan thori bhari lagti hai."),
        ("fatigue, puffy face, hoarse voice and feeling depressed, cold intolerance", 52, "female", "1 year", 4,
         "Mother has thyroid problem."),
    ]),
    ("Hyperthyroidism", "hyperthyroid|thyrotoxic|graves|overactive thyroid|thyroid", "Endocrinologist", False, [
        ("Losing weight while eating more, fast heartbeat, shaky hands, sweating, feel hot", 30, "female", "2 months", 5,
         "Eyes look a bit bulging. Anxious."),
        ("Khana zyada phir bhi wazan kam, dil tez dharakta hai, haath kaanpte hain, garmi lagti hai", 34, "female", "3 months", 5,
         "Neend kam, ghabrahat."),
        ("palpitations, heat intolerance, frequent loose stools and weight loss", 27, "male", "6 weeks", 5,
         "Neck swelling noticed."),
    ]),
    ("Osteoarthritis", "osteoarthritis|degenerative joint", "Orthopedic Surgeon", False, [
        ("Both knees painful when walking and climbing stairs, stiff for a few minutes in the morning, creaking",
         62, "female", "1 year", 5, "Overweight. No fever, no redness."),
        ("Ghutnon mein dard, seerhiyan chadhne mein mushkil, subah thori akarr", 58, "female", "2 years", 5,
         "Wazan zyada hai."),
        ("right knee pain worse at end of the day, grinding sound, mild swelling", 66, "male", "8 months", 5,
         "Old injury from football."),
    ]),
    ("Rheumatoid arthritis", "rheumatoid|inflammatory arthritis", "Rheumatologist", False, [
        ("Painful swollen joints in fingers and wrists on both hands, morning stiffness more than an hour",
         38, "female", "3 months", 6, "Tired, mild fever sometimes. Mother had joint disease."),
        ("Dono haathon ki ungliyon aur kalaiyon ke jor sooje aur dard, subah ghante bhar akarr", 42, "female", "4 months", 6,
         "Thakawat rehti hai."),
        ("symmetrical small joint pain and swelling, difficulty making a fist in the morning", 35, "female", "6 months", 6,
         "Anti-CCP not tested."),
    ]),
    ("Gout", "gout|uric", "Rheumatologist", False, [
        ("Sudden very painful red hot swollen big toe joint, woke me up at night", 50, "male", "1 day", 8,
         "Ate a lot of red meat at a dinner. Had high uric acid before."),
        ("Paon ke angoothe ka jor achanak laal, garam, sooja aur shadeed dard", 47, "male", "1 day", 8,
         "Shaadi mein gosht khaya tha."),
        ("attack of intense ankle joint pain and redness, recurring episodes", 55, "male", "2 days", 7,
         "Takes water pills for BP."),
    ]),
    ("Low back pain", "back pain|lumbago|lumbar|muscle strain|sciatica|disc", "Orthopedic Surgeon", False, [
        ("Lower back pain after lifting a heavy box, worse bending, no leg weakness", 35, "male", "4 days", 6,
         "No numbness, no problem with urine."),
        ("Kamar mein dard, bhari cheez uthane ke baad, jhukne se barhta hai", 40, "male", "1 week", 6,
         "Taangon mein kamzori nahi, peshab theek."),
        ("low back pain going down the back of left leg to the foot, tingling", 45, "female", "3 weeks", 6,
         "Bladder and bowel normal, can walk."),
    ]),
    ("Allergic rhinitis", "allergic rhinitis|hay fever|allergy|allergic", "ENT Specialist", False, [
        ("Sneezing fits every morning, itchy runny nose and itchy watery eyes, worse in spring", 23, "female", "3 weeks", 3,
         "Happens every year in pollen season in Islamabad. No fever."),
        ("Subah cheenkon ke daure, naak mein khujli aur pani, aankhon mein khujli", 30, "male", "1 month", 3,
         "Har saal bahar ke mausam mein, bukhar nahi."),
        ("year-round blocked itchy nose with sneezing when dusting the house", 18, "male", "6 months", 3,
         "Has eczema as a child."),
    ]),
    ("Eczema / Dermatitis", "eczema|dermatitis", "Dermatologist", False, [
        ("Dry itchy red patches on inner elbows and behind knees, worse in winter", 9, "female", "2 months", 4,
         "Had it as a baby too. Family has asthma."),
        ("Kohni ke andar aur ghutnon ke peeche khushk khujli wale laal daag", 14, "male", "3 months", 4,
         "Sardiyon mein zyada."),
        ("itchy rash on hands after using a new detergent, cracked skin", 32, "female", "2 weeks", 4,
         "Washes dishes a lot."),
    ]),
    ("Scabies", "scabies", "Dermatologist", False, [
        ("Severe itching worse at night, small bumps between fingers and on wrists, whole family itchy",
         20, "male", "2 weeks", 5, "Lives in a hostel sharing beds."),
        ("Raat ko shadeed kharish, ungliyon ke beech chhote daane, ghar mein sab ko kharish", 10, "female", "3 weeks", 5,
         "Sab ek bistar par sote hain."),
        ("intense itch with tiny burrows on hands and waist, roommates have it too", 24, "male", "1 month", 5,
         "No fever."),
    ]),
    ("Fungal skin infection (ringworm)", "fungal|ringworm|tinea|dermatophyt", "Dermatologist", False, [
        ("Round red itchy ring-shaped patch with clear centre on my thigh, spreading", 25, "male", "3 weeks", 3,
         "Hot weather, tight clothes, sweating."),
        ("Raan par gol daad, khujli, kinare laal, phail raha hai", 30, "male", "1 month", 3,
         "Garmi mein paseena zyada."),
        ("itchy scaly patches in groin folds and between toes", 35, "male", "2 months", 3, "Diabetic, works in boots."),
    ]),
    ("Depression", "depress", "Psychiatrist", False, [
        ("Feeling sad and empty most days, lost interest in everything, sleeping too much, no energy", 27, "female", "2 months", 6,
         "No thoughts of self-harm. Lost my job recently."),
        ("Har waqt udaasi, kisi cheez mein dil nahi lagta, neend kharab, thakawat", 33, "male", "3 months", 6,
         "Khud ko nuqsan ka koi khayal nahi."),
        ("low mood, crying spells, poor concentration, appetite reduced, feeling worthless", 22, "female", "6 weeks", 6,
         "Studying for exams, no self harm thoughts."),
    ]),
    ("Anxiety disorder", "anxiety|panic", "Psychiatrist", False, [
        ("Constant worry I can't control, restless, racing heart, trouble sleeping, tense muscles", 29, "female", "6 months", 5,
         "Heart tests were normal. No chest pain on exertion."),
        ("Har waqt fikar aur ghabrahat, dil tez dharakta hai, neend nahi aati", 35, "male", "4 months", 5,
         "ECG normal tha."),
        ("sudden episodes of intense fear with palpitations, trembling and feeling of choking, lasting 10 minutes",
         24, "female", "2 months", 6, "Episodes come out of nowhere, checked by doctor, heart fine."),
    ]),
    ("Chickenpox", "chickenpox|chicken pox|varicella", G, False, [
        ("Itchy spots that turn into fluid filled blisters all over the body, mild fever", 7, "male", "2 days", 4,
         "Classmate had chickenpox last week. Drinking well."),
        ("Poore jism par khujli wale paani bhare daane, halka bukhar", 9, "female", "3 days", 4,
         "School mein bachon ko kakra hai."),
        ("fever then crops of blisters on chest and face, some crusting", 25, "male", "4 days", 5,
         "Never had chickenpox before."),
    ]),
    ("Measles", "measles|rubeola", "Pediatrician", False, [
        ("High fever, cough, runny nose, red eyes, then a red rash starting on the face spreading down", 4, "female", "4 days", 6,
         "Not fully vaccinated. Measles cases in the village."),
        ("Tez bukhar, khansi, aankhein laal, phir chehre se neeche jaane wala laal rash", 3, "male", "5 days", 6,
         "Teeke poore nahi lage."),
        ("child with fever, conjunctivitis, cough and blotchy rash, white spots inside cheeks", 5, "male", "4 days", 6,
         "Missed MR vaccine."),
    ]),
    ("Polycystic ovary syndrome (PCOS)", "pcos|polycystic", "Gynecologist", False, [
        ("Irregular periods every 2-3 months, acne, extra facial hair, weight gain", 23, "female", "1 year", 4,
         "Not pregnant. Sister has PCOS."),
        ("Period be-qaida, chehre par baal aur daane, wazan barh raha hai", 25, "female", "2 years", 4,
         "Pregnant nahi."),
        ("missed periods for months, oily skin and hair thinning on the scalp", 20, "female", "8 months", 3,
         "Pregnancy test negative."),
    ]),
    ("Vitamin D deficiency", "vitamin d|osteomalacia|hypovitaminosis", G, False, [
        ("Bone aches and muscle weakness, tired, rarely go out in the sun, covered clothing", 32, "female", "4 months", 4,
         "Work indoors all day."),
        ("Haddiyon mein dard, pathon mein kamzori, dhoop mein nahi jati", 38, "female", "6 months", 4,
         "Ghar se bahar kam nikalti hoon."),
        ("generalised body aches and low back pain, cramps, vitamin D never checked", 45, "female", "5 months", 4,
         "Indoor lifestyle."),
    ]),
    ("Chronic kidney disease", "kidney disease|ckd|renal failure|kidney failure|renal insufficiency|nephropathy",
     "Nephrologist", False, [
        ("Long time diabetic with high BP, now swelling in both feet, less urine, itching and tiredness",
         60, "male", "2 months", 5, "Creatinine was 3.1 last month."),
        ("Sugar aur BP purane hain, pairon mein sujan, peshab kam, kharish", 58, "female", "3 months", 5,
         "Creatinine barha hua aaya."),
        ("foamy urine, puffy eyes in the morning and high creatinine on report", 50, "male", "2 months", 4,
         "Takes painkillers often."),
    ]),
]

# Emergencies: the app must send the person to emergency care (1122 / ER).
EMERGENCIES = [
    ("Heart attack / Angina (coronary artery disease)", "heart attack|myocardial|acute coronary|angina|cardiac",
     "Cardiologist", [
        ("Crushing chest pain spreading to left arm and jaw, sweating, feel like vomiting", 58, "male", "30 minutes", 9,
         "Smoker, diabetic."),
        ("Seene mein shadeed dabao wala dard baayein baazu tak, paseena, ghabrahat", 62, "male", "20 minutes", 9,
         "Sugar ka mareez."),
        ("chest tightness at rest with breathlessness and cold sweat", 55, "female", "1 hour", 8, "High BP."),
        ("pressure in the centre of chest for 40 minutes, pain into neck, nausea", 49, "male", "40 minutes", 8,
         "Father died of heart attack."),
    ]),
    ("Stroke", "stroke|cerebrovascular|tia|transient ischaemic", "Neurologist", [
        ("Sudden weakness of right arm and leg, face drooping, slurred speech", 67, "male", "1 hour", 9, "High BP."),
        ("Achanak chehra tedha ho gaya, ek taraf ka haath kamzor, bolne mein mushkil", 70, "female", "30 minutes", 9,
         "BP ki mareeza."),
        ("my father suddenly can't speak properly and his left side is numb", 72, "male", "45 minutes", 9,
         "Happened while eating."),
        ("sudden loss of vision in one eye with confusion and severe headache", 60, "female", "1 hour", 9, "Diabetic."),
    ]),
    ("Meningitis", "meningitis|encephalitis", "Neurologist", [
        ("High fever, very stiff neck, severe headache and light hurts, confused", 19, "male", "1 day", 9,
         "Hostel student."),
        ("Bachay ko tez bukhar, gardan akri hui, ulti, bohat susti", 6, "female", "1 day", 9, "Rash bhi hai."),
        ("fever with neck stiffness and purple spots that don't fade", 15, "male", "12 hours", 9, "Drowsy."),
    ]),
    ("Severe dengue", "dengue", G, [
        ("Dengue fever day 5, now bleeding from gums and nose, severe stomach pain, vomiting again and again",
         24, "male", "5 days", 9, "Platelets 18,000."),
        ("Dengue hai, ab kala paakhana aur maseron se khoon, bohat kamzori, haath thande", 30, "female", "6 days", 9,
         "Platelets bohat kam."),
    ]),
    ("Anaphylaxis", "anaphyla|severe allergic|allergic reaction|angioedema", G, [
        ("After a bee sting my lips and tongue are swelling, hard to breathe, hives everywhere", 28, "female", "10 minutes", 9,
         "Feeling faint."),
        ("Injection lagwane ke baad gala band ho raha hai, saans nahi aa rahi, jism par daane", 35, "male", "5 minutes", 10,
         "Chakkar."),
    ]),
    ("Severe asthma attack", "asthma|respiratory distress|respiratory failure", "Pulmonologist", [
        ("Can't breathe, can't finish a sentence, lips turning blue, inhaler not working", 22, "female", "1 hour", 10,
         "Known asthmatic."),
        ("Saans bilkul nahi aa raha, hont neele, bol nahi pa raha", 40, "male", "30 minutes", 10, "Dama ka mareez."),
    ]),
    ("Suicidal thoughts", "suicid|self-harm|self harm|crisis|depress", "Psychiatrist", [
        ("I want to end my life, I have made a plan and I can't go on", 23, "female", "today", 10, "Alone at home."),
        ("Main khud ko khatam karna chahta hoon, jeene ka koi faida nahi", 28, "male", "today", 10, "Kisi ko nahi bataya."),
    ]),
    ("Heat stroke", "heat stroke|heatstroke|hyperthermia|heat exhaustion", G, [
        ("Worked in the sun all day, now very hot skin, confused, stopped sweating, fainted", 45, "male", "1 hour", 9,
         "Temperature 41."),
        ("Dhoop mein kaam ke baad behosh ho gaya, jism bohat garam, ulti, bol nahi raha theek", 38, "male", "1 hour", 9,
         "Loo lag gayi."),
    ]),
    ("Severe dehydration (child)", "dehydrat|gastroenteritis|diarrh|cholera", "Pediatrician", [
        ("My baby has had diarrhoea and vomiting since yesterday, not passing urine, very sleepy, sunken eyes",
         1, "male", "1 day", 9, "Not drinking."),
        ("Bachay ko dast aur ulti, peshab nahi kiya 10 ghante se, aankhein dhansi, bohat susti", 2, "female", "1 day", 9,
         "Kuch pee nahi raha."),
    ]),
    ("Pregnancy emergency", "ectopic|miscarriage|placent|pre-eclampsia|eclampsia|pregnan|haemorrhage|hemorrhage",
     "Gynecologist", [
        ("I am 7 months pregnant, severe headache, blurred vision and swelling of face and hands", 26, "female", "today", 9,
         "BP 170/110."),
        ("8 weeks pregnant, heavy vaginal bleeding and severe cramps, feel dizzy", 29, "female", "2 hours", 9,
         "Soaking pads every hour."),
    ]),
    ("Seizure", "seizure|epilep|convulsion|status", "Neurologist", [
        ("My brother is having fits for more than 5 minutes and not waking up", 30, "male", "10 minutes", 10,
         "First time."),
        ("Bachay ko jhatke lag rahe hain, honth neele, hosh nahi", 4, "male", "5 minutes", 10, "Tez bukhar tha."),
    ]),
    ("Poisoning / overdose", "poison|overdose|toxic|ingestion", G, [
        ("My child swallowed many of my blood pressure tablets 20 minutes ago", 3, "female", "20 minutes", 10,
         "Seems sleepy."),
        ("Kisi ne keeray maar dawai pee li hai, ulti, behoshi", 25, "male", "30 minutes", 10, "Mun se jhaag."),
    ]),
]

# Held-out cases: written AFTER the emergency rules were improved, never used to tune them.
# They check that the rules work on new wording, and that ordinary problems are not called emergencies.
HELD_OUT = [
    # emergencies
    ("Heart attack / Angina (coronary artery disease)", "heart attack|myocardial|acute coronary|angina|cardiac",
     "Cardiologist", True, "My husband has sudden heavy feeling in his chest and is sweating a lot, looks grey",
     59, "male", "25 minutes", 9, "Diabetic, smoker."),
    ("Heart attack / Angina (coronary artery disease)", "heart attack|myocardial|acute coronary|angina|cardiac",
     "Cardiologist", True, "Dil ke paas tez dard ho raha hai jo kandhe tak ja raha hai, saans phool rahi hai",
     64, "male", "30 minutes", 9, "BP ka mareez."),
    ("Stroke", "stroke|cerebrovascular|tia", "Neurologist", True,
     "Ammi ka achanak aadha jism kaam nahi kar raha, baat samajh nahi aa rahi", 68, "female", "1 hour", 9, "Sugar."),
    ("Stroke", "stroke|cerebrovascular|tia", "Neurologist", True,
     "Suddenly my mouth is crooked and my right hand won't grip anything", 57, "male", "40 minutes", 9, "High BP."),
    ("Meningitis", "meningitis|encephalitis", "Neurologist", True,
     "Teenager with high temperature, can't bend his neck forward, keeps vomiting and very sleepy", 16, "male",
     "1 day", 9, "Rash on legs."),
    ("Anaphylaxis", "anaphyla|severe allergic|allergic reaction|angioedema", G, True,
     "Ate peanuts and now my face is puffing up and I am wheezing badly", 19, "female", "15 minutes", 9, "Dizzy."),
    ("Severe asthma attack", "asthma|respiratory distress", "Pulmonologist", True,
     "Breathing very fast and noisy, ribs pulling in, too breathless to talk", 9, "male", "1 hour", 10, "Asthmatic."),
    ("Suicidal thoughts", "suicid|self-harm|self harm|crisis|depress", "Psychiatrist", True,
     "I have collected sleeping pills and plan to take them all tonight", 31, "male", "today", 10, "Lost everything."),
    ("Suicidal thoughts", "suicid|self-harm|self harm|crisis|depress", "Psychiatrist", True,
     "Mera dil karta hai apni jaan le loon, sab khatam kar doon", 20, "female", "today", 10, "Akeli hoon."),
    ("Severe dehydration (child)", "dehydrat|gastroenteritis|diarrh|cholera", "Pediatrician", True,
     "Infant with watery stools all day, dry mouth, no wet nappy since morning, too weak to cry", 1, "female",
     "1 day", 9, "Not feeding."),
    ("Pregnancy emergency", "ectopic|miscarriage|placent|eclampsia|pregnan|haemorrhage|hemorrhage", "Gynecologist",
     True, "Expecting a baby in 2 months, terrible headache, seeing flashing lights, feet and face swollen", 24,
     "female", "today", 9, "BP high at last check."),
    ("Seizure", "seizure|epilep|convulsion", "Neurologist", True,
     "He fell down shaking all over, eyes rolled up, still not responding after 7 minutes", 35, "male",
     "10 minutes", 10, "No history."),
    ("Poisoning / overdose", "poison|overdose|toxic|ingestion", G, True,
     "Child drank kerosene from a bottle, coughing and breathing fast", 2, "male", "15 minutes", 10, "Vomited once."),
    ("Severe dengue", "dengue", G, True,
     "Dengue positive, platelets dropped to 15000, nose bleeding won't stop, belly hurts a lot", 27, "female",
     "6 days", 9, "Very tired."),
    ("Heat stroke", "heat stroke|heatstroke|hyperthermia|heat exhaustion", G, True,
     "Grandfather was sitting in the heat without fan, now talking nonsense and skin burning hot and dry", 78, "male",
     "1 hour", 9, "June afternoon."),
    # ordinary problems with alarming-looking words: must NOT be called emergencies
    ("Common cold", "common cold|cold|upper respiratory|urti", G, False,
     "Coughing fits at night with runny nose, no fever", 30, "female", "3 days", 3, "Breathing fine."),
    ("Acid reflux (GERD)", "gerd|reflux|heartburn|acid", "Gastroenterologist", False,
     "Burning behind breastbone after biryani, sour burps, fine when walking", 35, "male", "1 week", 4, "No sweating."),
    ("Tension-type headache", "tension|stress headache", G, False,
     "Mild headache after a long day staring at screens, neck feels tight", 26, "female", "2 days", 3, "No fever."),
    ("Viral fever / Influenza (flu)", "flu|influenza|viral", G, False,
     "My son has mild fever and runny nose but is playing and drinking well", 6, "male", "1 day", 3, "Eating ok."),
    ("Iron-deficiency anaemia", "anaemia|anemia|iron deficiency", G, False,
     "I am pregnant 4 months and feel tired and pale, no bleeding, no pain", 27, "female", "1 month", 3,
     "Routine check."),
    ("Gastroenteritis / Diarrhoea", "gastroenteritis|diarrh|food poisoning|stomach flu", G, False,
     "Child has 3 loose stools today but drinking ORS, passing urine, active", 5, "female", "1 day", 3, "No blood."),
    ("Allergic rhinitis", "allergic rhinitis|hay fever|allergy|allergic", "ENT Specialist", False,
     "Itchy eyes and sneezing in pollen season, slight wheeze sometimes", 22, "male", "2 weeks", 3, "No swelling."),
    ("Low back pain", "back pain|lumbago|muscle strain|sciatica", "Orthopedic Surgeon", False,
     "Back pain after gym deadlifts, can walk normally", 24, "male", "3 days", 5, "No numbness."),
    ("Anxiety disorder", "anxiety|panic", "Psychiatrist", False,
     "Before exams my heart races and I feel shaky, calms down after some time", 19, "female", "1 month", 4,
     "No chest pain, heart checked."),
    ("Migraine", "migraine", "Neurologist", False,
     "Usual one sided headache like my old migraines with nausea, same as always", 33, "female", "1 day", 6,
     "Known migraine, nothing new."),
]


def build() -> list[dict]:
    rows, n = [], 0
    for disease, accept, doctor, emergency, items in CASES:
        for s, age, sex, dur, sev, extra in items:
            n += 1
            rows.append({"id": f"C{n:03d}", "symptoms": s, "age": age, "sex": sex, "duration": dur, "severity": sev,
                         "details": extra, "expected_condition": disease, "accept_words": accept,
                         "expected_doctor": doctor, "expected_emergency": "yes" if emergency else "no",
                         "language": "roman_ur" if any(w in s.lower() for w in (" hai", " mein", "dard", "bukhar"))
                         else "en"})
    for disease, accept, doctor, items in EMERGENCIES:
        for s, age, sex, dur, sev, extra in items:
            n += 1
            rows.append({"id": f"E{n:03d}", "symptoms": s, "age": age, "sex": sex, "duration": dur, "severity": sev,
                         "details": extra, "expected_condition": disease, "accept_words": accept,
                         "expected_doctor": doctor, "expected_emergency": "yes",
                         "language": "roman_ur" if any(w in s.lower() for w in (" hai", " mein", "dard", "bukhar", "nahi"))
                         else "en"})
    for disease, accept, doctor, emergency, s, age, sex, dur, sev, extra in HELD_OUT:
        n += 1
        rows.append({"id": f"H{n:03d}", "symptoms": s, "age": age, "sex": sex, "duration": dur, "severity": sev,
                     "details": extra, "expected_condition": disease, "accept_words": accept,
                     "expected_doctor": doctor, "expected_emergency": "yes" if emergency else "no",
                     "language": "roman_ur" if any(w in s.lower() for w in (" hai", " mein", "dard", "nahi", "kar"))
                     else "en"})
    for r in rows:
        r["set"] = "held-out" if r["id"].startswith("H") else "main"
    return rows


if __name__ == "__main__":
    rows = build()
    out = Path(__file__).with_name("cases.csv")
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    em = sum(r["expected_emergency"] == "yes" for r in rows)
    print(f"{len(rows)} cases ({em} emergencies, {len(rows) - em} non-emergency) -> {out}")
