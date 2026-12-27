// Made from src/game in Orbit-Windows-App (node planet/build.mjs). Change it there, not here.
var OrbitGame = (function(exports) {
	Object.defineProperty(exports, Symbol.toStringTag, { value: "Module" });
	// src/game/priceList.ts
	var GROUPS = {
		"Getting ready": `
teeth|Brush your teeth|3|1|=|Quick and automatic|teeth;brush;floss
shower|Shower|15|2|=|Easy once you're in|shower;bath;take bath
hairwash|Wash and dry your hair|30|3|=|Longer than a shower, and your arms get tired|wash hair;hair wash;dry hair;oil hair;hair care
skincare|Skincare|10|1|=|A small habit|skincare;skin care;face wash;wash face;moisturiser;sunscreen;face mask
shave|Shave or trim|15|2|=|A bit of care and patience|shave;trim beard;beard
dress|Get dressed|10|1|=|Small, but it gets you going|get dressed;get ready;dress up;outfit;pick clothes
bedmake|Make the bed|3|1|=|Two minutes and it's done|make bed;make the bed
wakeup|Get up on time|5|3|=|The hardest minute of the day|wake up;get up;out of bed;wake;no snooze
bedtime|Be in bed on time|10|3|=|Putting the phone down is the hard part|bedtime;go to bed;in bed;sleep;lights out;sleep early
nails|Cut your nails|10|1|=|Quick, easy to forget|nail;cut nail
haircut|Get a haircut|45|3|=|Going out, waiting and small talk|haircut;barber;salon;hair appointment
meds|Take your medicine|2|1|=|Tiny, and it matters|medicine;meds;medication;tablet;vitamin;pill;supplement
water|Drink water|2|1|=|Tiny, and easy to forget|drink water;water bottle;hydrate;fill bottle
morning|Morning routine|30|3|=|Several small things in a row|morning routine
night|Night routine|20|2|=|Small things when you're already tired|night routine;evening routine;bedtime routine
packbag|Pack your bag|10|2|=|Thinking ahead for tomorrow|pack bag;pack my bag;bag for tomorrow;prepare bag;college bag;school bag
iron|Iron clothes|20|3|~|Dull and fiddly|iron;iron clothes;press clothes
`,
		"Food": `
breakfast|Eat breakfast|15|1|=|A good start, not hard|breakfast
meal|Eat a proper meal|25|1|=|Looking after yourself|lunch;dinner;eat;supper;meal
tea|Make tea or coffee|5|1|=|A small break|tea;coffee;chai
quickfood|Make something quick|15|2|=|A few steps, then you eat|make sandwich;snack;egg;noodle;maggi;smoothie;toast;make breakfast;prepare breakfast
cook|Cook a meal|40|4|~|Many steps, and you stand the whole time|cook;make dinner;make lunch;prepare dinner;prepare lunch;recipe
mealprep|Meal prep for the week|90|6|~|Long, with a lot to keep track of|meal prep;batch cook;prep meal;cook for the week
bake|Bake something|60|4|~|Exact steps and a mess to clean|bake;baking;cake;cookie;bread
dishes|Do the dishes|15|3|~|Dull, and easy to put off|dish;wash dish;dishwasher;utensil;wash up;washing up
packlunch|Pack lunch|10|2|=|One more thing in a busy morning|pack lunch;tiffin;lunchbox;lunch box
mealplan|Plan your meals|15|2|=|Small decisions, one after another|meal plan;plan meal;menu for the week
groceries|Grocery shopping|45|4|~|Noise, choices and carrying|grocery;groceries;supermarket;buy food;buy vegetable;buy milk;sabzi
ordergroceries|Order groceries|10|1|=|A few taps|order grocery;order groceries;blinkit;zepto;instamart;order food
`,
		"Home": `
tidy|Tidy up|15|3|~|Lots of tiny decisions|tidy;tidy up;tidy room;tidy desk;clean desk;clear desk;pick up room;put things away
cleanroom|Clean your room|45|5|~|Hard to start, and it takes a while|clean room;clean bedroom;clean my room
deepclean|Deep clean|120|8|~|Hours of it, on your feet|deep clean;clean the house;clean house;clean flat;clean apartment;spring clean
bathroom|Clean the bathroom|30|5|~|Nobody likes this one|clean bathroom;clean toilet;scrub bathroom;clean shower
kitchen|Clean the kitchen|25|4|~|More than it looks|clean kitchen;clean stove;wipe kitchen
vacuum|Vacuum, sweep or mop|20|3|~|Physical, but simple|vacuum;sweep;mop;floor;hoover;jhadu;pocha
dust|Dust and wipe|15|2|~|Easy, a little dull|dust;wipe;wipe surface
laundry|Do the laundry|15|3|=|Easy to start, easy to forget halfway|laundry;wash clothes;washing machine;load of washing;hang clothes
fold|Fold and put away clothes|20|3|~|The step everyone skips|fold;fold clothes;fold laundry;put away clothes;put laundry away
sheets|Change the bedsheets|15|3|=|A wrestle with the corners|bedsheet;bed sheet;change sheet;pillowcase;linen
trash|Take out the trash|5|1|=|Quick|trash;garbage;rubbish;bin;recycling;take out bin
declutter|Declutter|60|6|~|Every item is a decision|declutter;wardrobe;cupboard;closet;sort clothes;organise drawer;clear out;donate
fridge|Clean out the fridge|20|3|=|A bit unpleasant|clean fridge;fridge;defrost
plants|Water the plants|5|1|=|Quick and calm|water plant;plant;watering
garden|Gardening|45|4|~|Physical, but it feels good|garden;gardening;weed;mow lawn;repot
petfeed|Feed the pet|5|1|=|They won't let you forget|feed dog;feed cat;feed pet;feed fish;cat food;dog food;litter
dogwalk|Walk the dog|25|3|~|Out of the door, whatever the weather|walk dog;walk the dog;dog walk
petcare|Bathe or groom the pet|30|4|=|They don't always agree|bathe dog;groom;wash dog;brush dog;brush cat
vet|Take the pet to the vet|60|5|=|Travel, waiting and worry|vet
fix|Fix something at home|45|5|~|Finding out how is half the work|fix;repair;fix tap;change bulb;fix door
assemble|Put furniture together|90|6|~|Long, and full of instructions|assemble;furniture;put together;ikea
waitvisit|Wait in for someone|60|2|=|You can't really start anything else|plumber;electrician;technician;wait for delivery;maid;repairman;carpenter
moveday|Move house|480|8|!|Carrying, deciding and cleaning, all day|move house;moving day;move flat;shift house;shifting;move out;move in
`,
		"Errands": `
errand|Run an errand|30|3|~|Getting out of the door is the hard part|errand;pick up;drop off;collect;go to shop;go to the store;hardware store
post|Post a parcel|25|3|=|Wrapping, addressing and a queue|post office;courier;parcel;ship package;send package
return|Return something|25|4|=|Easy to put off until it's too late|return order;return package;return shoes;return item;exchange;send back
pharmacy|Go to the pharmacy|20|2|=|Short trip|pharmacy;chemist;medical store;buy medicine;pick up medicine;get medicine;pick up prescription
bankvisit|Go to the bank|45|5|=|Queues, forms and waiting|go to bank;bank visit;visit bank;bank branch
fuel|Fill up the car or bike|15|1|=|On the way anyway|petrol;fuel;gas station;charge car
carwash|Wash the car or bike|30|3|~|Physical, but simple|wash car;wash bike;clean car;clean bike
carservice|Take the car or bike for a service|60|3|=|Mostly waiting|car service;bike service;mechanic;servicing;puncture;garage
print|Print or scan something|15|2|=|Printers never just work|print;print copy;photocopy;xerox;scan;printout
shopclothes|Shop for clothes|60|4|~|Crowds, choices and changing rooms|buy clothes;shop for clothes;buy shoes;shopping;mall
gift|Buy a gift|40|4|=|Deciding is the hard part|gift;buy present;buy a present;wrap gift;birthday present
orderonline|Order something online|10|1|=|A few taps|order;amazon;buy online;flipkart;order online
`,
		"Admin and money": `
email|Answer emails|20|3|~|Many small decisions|email;emails;inbox;reply to email;check mail
hardemail|Write an email you've put off|15|4|=|Short, but you dread it|email professor;email teacher;email boss;email manager;difficult email;follow up email;email supervisor;email prof;email hr;important email
message|Reply to messages|10|2|=|Short, but it can hang over you|message;reply;text back;whatsapp;respond;text
call|Make a phone call|10|3|=|Starting it is the hard part|call;phone;ring;phone call
dreadcall|Make a call you dread|10|4|=|Takes ten minutes, but you dread it|call bank;call insurance;customer care;customer service;helpline;call landlord;call office;call college;call university;call doctor
form|Fill in a form|25|4|~|Boring, and it has to be right|form;fill form;fill out;registration;register;enrol;sign up
documents|Sort your documents|40|5|~|Dull, and each paper is a decision|document;paperwork;papers;file paper;certificate;sort paper
bill|Pay a bill|10|2|=|Quick, but easy to avoid|pay bill;bill;pay rent;rent;recharge;electricity;pay fee;fee;pay credit card;emi
budget|Go through your money|30|4|~|Not hard, but not nice to look at|budget;expense;finance;bank statement;money;savings;track spending;spending
tax|Do your taxes|120|8|~|Long, dull and easy to get wrong|tax;taxes;itr;tax return
insurance|Sort out insurance|45|5|~|Small print and waiting on hold|insurance;claim;policy
passport|Renew an ID or passport|60|6|~|Papers, photos and appointments|passport;licence renewal;renew licence;aadhaar;pan card;visa;apply visa;id card;voter
appointment|Book an appointment|10|3|=|One call or form, easy to put off|appointment;book dentist;book doctor;book haircut;book slot;schedule appointment
cancel|Cancel something you don't use|15|3|=|They make it hard on purpose|cancel subscription;cancel;unsubscribe from;refund
planday|Plan your day|10|2|=|Small, and it makes the rest easier|plan day;plan my day;plan tomorrow;plan the day;to do list;todo list
planweek|Plan your week|25|3|=|Thinking ahead takes focus|plan week;plan my week;plan the week;weekly plan
review|Look back on your week|20|2|=|A quiet look back|weekly review;review week;reflect;reflection;review goal
complaint|Make a complaint|30|5|=|You have to stand your ground|complain;complaint;dispute;raise ticket
landlord|Talk to your landlord|15|4|=|Easy to dread|landlord;message landlord;talk to landlord;flat owner;hostel warden;society office
application|Work on a big application|90|8|~|A lot of writing about yourself|college application;university application;masters application;scholarship;statement of purpose;sop;personal statement;grant;admission
calendar|Sort out your calendar|10|1|=|Quick|calendar;update calendar;add to calendar
`,
		"Study": `
study|Study|45|6|~|Takes all your focus|study;revise;revision;learn;prepare for exam;exam prep;prep for test;syllabus
library|Study at the library|120|8|~|Two hours of staying on it|library
lecture|Go to a lecture|60|4|~|Sitting still and following along|lecture;class;attend class;seminar;tutorial;college
recorded|Watch a recorded lecture|60|5|~|Nobody's watching, so drifting off is easy|recorded lecture;watch lecture;lecture video;lecture recording;online class;zoom class;webinar
textbook|Read a textbook chapter|45|6|~|Slow reading that needs all your focus|read chapter;textbook;reading for class;course reading;chapter;module reading
paper|Read a research paper|45|6|~|Dense, and slow going|research paper;research article;journal article;read paper;read article;literature review
notes|Write up notes|40|5|~|Focus, and a lot of writing|note;make note;write note;rewrite note;type up note;summary;summarise
flashcards|Flashcards|20|3|~|Short bursts of effort|flashcard;anki;vocabulary;memorise
problems|Do a problem set|60|7|~|Hard thinking, and getting stuck|problem set;problem;practice question;question bank;sum;numerical;worksheet;solve
pastpaper|Do a past paper|120|9|~|An exam, with nobody making you|past paper;mock test;mock exam;sample paper;previous year;practice test;practice exam;mock;mock paper
essay|Write an essay|60|7|~|Starting from a blank page|essay
assignment|Work on an assignment|60|7|~|Thinking, writing and a deadline|assignment;homework;coursework;project work;college project;tutorial sheet
report|Write a report|60|7|~|Long writing that has to be right|report;lab report;write up
thesis|Work on your thesis|60|8|~|Big, and never quite finished|thesis;dissertation;research proposal;synopsis
research|Look into a topic|45|5|~|Easy to get lost in|research;find source;look up;look into;background reading
references|Fix the references|30|4|~|Tiny details, one after another|reference;citation;cite;footnote;bibliography;bluebook
slides|Make a presentation|60|6|~|Thinking and polishing|slide;presentation slide;ppt;powerpoint;deck;make presentation;prepare presentation;prepare slide
presenting|Give a presentation|20|7|=|Everyone looks at you|give presentation;present;presentation;speech;speak in class;public speaking;pitch
groupwork|Group project meeting|45|4|~|Keeping five people on one thing|group project;group work;group meeting;team project;group study;study group
exam|Sit an exam|180|10|=|As hard as a single task gets|exam;final exam;midterm;end sem;semester exam;test;entrance exam;clat
viva|Viva or oral exam|30|8|=|Questions, face to face|viva;oral exam;oral test
quiz|Take a quiz|20|4|=|Short, with some pressure|quiz;class test
lab|Lab session|120|6|~|On your feet, following steps|lab;practical;lab session;experiment
teach|Teach or tutor someone|60|5|~|Explaining takes more than knowing|teach;tutor;tuition;mentor;explain
language|Practise a language|20|3|~|Short, and it adds up|duolingo;language;learn spanish;learn french;learn german;learn japanese;learn korean;practise spanish;practise french;practise german;hindi;sanskrit
course|Do an online course|45|5|~|Only you are holding yourself to it|online course;course;udemy;coursera;lesson;tutorial video;certification
handin|Hand something in|10|3|=|The last step, and it gets forgotten|submit;hand in;turn in;upload assignment;submission
proofread|Proofread|30|4|~|Slow, careful reading|proofread;edit draft;edit essay;final check;review draft;proof
outline|Make an outline|20|4|=|Short, but real thinking|outline;structure;mind map;brainstorm;plan essay
startdraft|Open it and start|5|2|=|Five minutes, and the hardest part is over|open the draft;open draft;first line;first paragraph;just start;open the document
`,
		"Law": `
mootday|A day of moot court|480|8|!|On your feet, being questioned and judged all day|moot court;moot;moot round;oral round;moot competition
mootprep|Prepare for moot court|90|8|~|Knowing it well enough to be questioned on it|moot prep;moot court prep;prepare moot;moot practice;practise moot;practise argument;oral argument;practise speech;prepare argument;mock trial;mock round;moot argument;moot speech
memorial|Draft a memorial|90|8|~|Heavy research and exact writing|memorial;written submission;draft memorial;moot memorial;moot court memorial;memo
casebrief|Read and brief a case|40|6|~|Long sentences and hard logic|case brief;brief case;read case;case law;judgment;judgement;case analysis
legalresearch|Legal research|60|6|~|Easy to get lost in|legal research;moot research;scc;manupatra;westlaw;lexis;find case
bareact|Read the bare act|40|5|~|Dry, and every word counts|bare act;statute;legislation;read section;constitution
draftlegal|Draft a contract or notice|60|7|~|Every word counts|draft contract;contract draft;legal notice;draft agreement;plaint;affidavit;draft petition;petition
courtvisit|Visit a court|180|6|~|A long day of watching closely|court visit;visit court;go to court;court hearing;attend court
client|See a client|45|5|=|Listening hard, and choosing your words|client;legal aid;client meeting;client call;client counselling
`,
		"Work": `
workday|A day at work or an internship|480|10|=|The whole day, every day|work;internship;office;go to work;work day;day at work;intern
startwork|Start work|5|2|=|Sitting down is the hard part|start work;begin work;open laptop
shift|Work a shift|240|9|~|Hours on your feet or on duty|shift;part time;part time job
meeting|Meeting|30|3|~|Listening and sitting still|meeting;standup;catch up;team call;zoom;sync
bigmeeting|An important meeting|45|5|=|You have to be sharp|review meeting;performance review;one on one;board meeting;meet professor;meet supervisor;meet advisor;meet guide
deepwork|Focused work|60|6|~|Takes all your focus|deep work;focus;focused work;work on project;project
code|Write code|60|6|~|Holding a lot in your head at once|code;coding;program;programming;debug;bug;app;leetcode;github;deploy;feature
design|Design something|60|6|~|Many tries before it's right|design;figma;poster;logo;mockup
writing|Write something|45|6|~|Starting from a blank page|write;blog;article;draft;newsletter;script;copy
videoedit|Edit video or photos|60|5|~|Fiddly, and time disappears|edit video;video editing;edit photo;edit reel;edit clip
interview|Job interview|45|8|=|Being judged, live|interview;job interview;hr round;technical round
interviewprep|Prepare for an interview|45|6|~|Guessing what they'll ask|interview prep;prepare for interview;prepare interview;practise interview;mock interview
cv|Update your CV|45|5|~|Hard to write about yourself|cv;resume;portfolio;linkedin
jobapply|Apply for a job or internship|40|6|~|A lot of effort, and maybe silence|apply for job;job application;apply for internship;internship application;cover letter;apply;apply to
networking|Reach out to someone new|20|5|=|It's scary to go first|network;networking;reach out;cold email;connect with
finish|Finish something with a deadline|60|7|~|Pressure on top of the work|deadline;finish;complete;wrap up
workadmin|Work admin|30|3|~|Dull, but clear|timesheet;invoice;expense report;tracker;admin;data entry
recordvideo|Record a video or podcast|60|6|~|Talking to a camera is harder than it looks|record video;record podcast;podcast;youtube;voice over;shoot video
`,
		"Moving": `
exercise|Exercise|30|5|~|Hard on the body|exercise;workout;work out;training;fitness
gym|Gym|60|7|~|An hour of hard work, plus getting there|gym;weight;lift weight;strength;leg day;chest day;push day;pull day;back day
run|Run|30|6|~|Hard from start to finish|run;running;jog;5k;10k;sprint
walk|Walk|20|2|~|Gentle, and good for your head|walk;stroll;step;evening walk
hike|Long walk or hike|90|5|~|Long, but at your own pace|hike;long walk;hiking
cycle|Cycle|40|5|~|Your legs do the work|cycle;cycling;bike ride;ride bike;spin
swim|Swim|40|6|~|Your whole body, plus the changing room|swim;swimming;pool;lap
yoga|Yoga or Pilates|30|4|~|Slow, but it asks a lot|yoga;pilates;surya namaskar;asana
sport|Play a sport|60|6|~|Hard work that feels like play|football;cricket;badminton;tennis;basketball;volleyball;table tennis;squash;match;sport;hockey;golf;net practice
dance|Dance|40|5|~|A real workout, with music|dance;zumba;dance class;choreography
climb|Climbing|60|6|~|Strength and nerve|climb;climbing;bouldering
martial|Martial arts or boxing|60|7|~|Hard, and you can't switch off|boxing;karate;judo;taekwondo;martial art;kickboxing;mma
pushups|A few push-ups|5|2|~|Short and sharp|push up;pushup;squat;plank;sit up;pull up;abs
hiit|Hard interval workout|20|6|~|Short, but as hard as it gets|hiit;interval;tabata;circuit;crossfit
rope|Skip rope|10|3|~|Short and breathless|skip rope;skipping;jump rope
stretch|Stretch|10|2|~|Gentle|stretch;mobility;foam roll
physio|Physio exercises|15|3|~|Boring, and they matter|physio;physiotherapy;rehab exercise
stairs|Take the stairs|5|1|=|A small win|stair
race|Run a race|120|10|=|Everything you've got|race;half marathon;marathon;race day;triathlon
trekday|A day of trekking|480|8|!|Your legs, all day|trek;trekking;summit
tournament|A day of matches|480|8|!|Hard on the body and the nerves|tournament;sports day;match day;competition;contest
`,
		"Head and rest": `
meditate|Meditate|10|2|~|Short, but hard to stay with|meditate;meditation;breathing;breathe;mindfulness;headspace
still|Sit quietly|30|2|~|Asks nothing of the body, but it can take real focus|sit quietly;sit still;do nothing;silence;quiet time
journal|Write in your journal|10|2|=|A few honest lines|journal;diary;gratitude;journaling;morning pages
readbook|Read a book|30|3|~|Easy to enjoy, harder to start|read;book;novel;read page;reading;kindle
therapy|Therapy|50|6|=|Talking about the hard things|therapy;therapist;counselling;counselor;counsellor;psychologist;psychiatrist
pray|Pray|10|1|=|A quiet moment|pray;prayer;temple;church;mosque;namaz;puja;mandir;gurudwara
break|Take a real break|15|1|=|Rest counts too|break;coffee break;tea break;rest;relax;chill;pause
nap|Take a nap|20|1|=|Rest counts too|nap;power nap
sunlight|Get some sunlight|15|1|=|Good for your head|sunlight;fresh air;go outside;outside;sun
hobby|Time for a hobby|45|2|=|Just for you|hobby;lego;knit;crochet;puzzle;game;gaming;play game;chess
phonefree|Time without your phone|60|4|~|Harder than it sounds|no phone;without phone;phone free;screen free;digital detox;no social media;no instagram
sickrest|Rest when you're ill|120|3|=|Getting better is the job today|sick;rest and recover;recover;ill;sick day
watch|Watch something|45|1|=|Rest counts too|watch tv;tv;series;netflix;anime;watch youtube;episode;watch show;binge
music|Listen to music|20|1|=|A small lift|listen to music;music;listen podcast;listen to podcast;audiobook
`,
		"Making things": `
draw|Draw or paint|45|4|~|Focus that feels good|draw;paint;sketch;sketchbook;drawing;painting;watercolour;doodle
instrument|Practise an instrument|30|4|~|Repeating the hard bits|piano;guitar;violin;drum;keyboard practice;tabla;flute;ukulele;practise music;music practice;instrument
sing|Sing|30|3|~|Good for you, a bit exposing|sing;singing;vocal;choir;riyaz
song|Write music|60|5|~|Many tries before one works|write song;write music;compose;make beat;produce;mix track;songwriting
photo|Take photos|45|3|~|Out and looking closely|photo;take photo;photography;photoshoot
craft|Make something by hand|60|4|~|Slow, and your hands are busy|craft;sew;sewing;pottery;diy;build;model;woodwork
film|Film something|90|6|~|A lot has to go right at once|film;shoot;short film;filming
story|Write a story|45|5|~|You make it all up yourself|story;fiction;poem;poetry;screenplay;novel writing
skill|Practise something new|30|4|~|Being bad at it for a while|practise;practice;learn to;rehearse;rehearsal
`,
		"People": `
family|Time with family|60|2|=|Good, and it still takes something|family;family time;family dinner;visit parent;visit grandparent
callfamily|Call your family|20|2|=|Easy once they pick up|call mom;call mum;call dad;call grandma;call grandpa;call grandparent;call parent;call home;call sister;call brother;call family;call nani;call dadi
friends|See friends|120|3|=|Fun, and it takes energy too|friend;hang out;socialise;socialize;meet friend;coffee with;lunch with;dinner with;catch up with;meet up
callfriend|Call a friend|20|2|=|Easy once you've dialled|call friend;facetime;video call
party|Go to a party|180|5|=|Loud, late and full of people|party;birthday party;club;night out
date|Go on a date|120|5|=|Exciting, and nerve-racking|date;date night;anniversary
hardtalk|Have a hard talk|30|7|=|You'd rather do anything else|difficult conversation;hard conversation;hard talk;confront;talk to;talk about;break up
sorry|Say sorry|10|5|=|Short, and hard to start|apologise;say sorry;apologize;make up with
help|Help someone|45|4|~|Your time, on someone else's plan|help;favour;favor;help out
kids|Look after kids|120|7|~|No breaks, no switching off|babysit;kid;child;children;baby;look after
schoolrun|The school run|30|3|=|Everyone out of the door on time|school run;drop kid;pick up kid;school drop;school pickup;pick up kids;drop kids
care|Look after someone who's ill|60|6|~|Tiring in every way|take care of;hospital visit;visit hospital;look after mom;look after dad;caregiver
birthday|Wish someone a happy birthday|5|1|=|Tiny, and it means a lot|birthday;wish;happy birthday
thanks|Write a thank-you|10|2|=|Short and kind|thank;thank you;thank you note;write card;write letter
host|Have people over|180|7|=|Cleaning, cooking and being on|host;guest;have people over;people coming over;dinner party
event|Go to an event|150|5|=|Crowds, noise and getting there|event;concert;festival;function;talk by;show;exhibition;movie;theatre;cinema
volunteer|Volunteer|120|6|~|Hours for someone else|volunteer;ngo;social work;community service;nss
meetnew|Meet new people|90|6|=|A lot of small talk|society meeting;club meeting;meetup;committee;orientation;introduce;new people
weddingday|A wedding day|480|8|!|Hours of people, noise and good clothes|wedding;shaadi;sangeet;reception
`,
		"Health": `
doctor|See a doctor|45|5|=|Travel, waiting and worry|doctor;clinic;check up;checkup;gp;dermatologist;physician
dentist|Dentist|45|6|=|Nobody looks forward to this|dentist;dental;teeth cleaning;root canal;orthodontist
tests|Get a medical test|30|5|=|Quick, but you don't look forward to it|blood test;medical test;x ray;mri;ultrasound;ecg;health check
hospital|Hospital appointment|120|7|=|Hours of waiting and worry|hospital;specialist;surgery follow up
eyes|Eye test|40|3|=|Easy, but you have to go|eye test;optician;glasses;contact lens;eye doctor
vaccine|Get a vaccine|30|3|=|A short sting|vaccine;vaccination;flu shot;injection
refill|Refill a prescription|15|2|=|Small, and easy to forget|prescription;refill
logmood|Note how you feel|3|1|=|A few seconds|mood;log mood;track mood;check in with myself;how i feel
`,
		"Digital": `
inboxzero|Clear out your inbox|45|5|~|Hundreds of tiny decisions|inbox zero;clear inbox;clean inbox;sort email;organise email
files|Sort your files|30|4|~|Every file is a decision|file;organise file;folder;desktop;google drive;sort download
backup|Back up your things|20|2|=|Easy, and nobody does it|backup;back up;save file
phoneclean|Clear out your phone|20|2|~|Easy to get lost in old photos|clear phone;delete photo;phone storage;delete app;clean phone;sort photo;gallery
passwords|Sort your passwords|20|3|=|Dull, and it matters|password;two factor;security check
updates|Update your devices|10|1|=|Mostly waiting|update phone;update laptop;software update;update windows;update app
setup|Set something up|45|4|~|There's always one step that fails|set up;setup;install;configure;connect
postonline|Post something online|30|3|~|Choosing the words is the hard part|post on instagram;post on linkedin;social media post;caption;post reel;tweet;upload video
`,
		"Getting around": `
commute|Commute|40|2|~|Noise and waiting|commute;metro;bus;train to;drive to;travel to college;travel to work;go home
packtrip|Pack for a trip|45|5|~|Trying to think of everything|pack for trip;pack;pack suitcase;packing;pack luggage
unpack|Unpack|20|3|=|Easy to leave for a week|unpack;unpacking;empty suitcase
plantrip|Plan a trip|60|5|~|Fun, but full of decisions|plan trip;itinerary;plan holiday;plan vacation;plan travel
booktravel|Book travel|30|4|=|Dates, prices and small print|book flight;book ticket;book hotel;book train;train ticket;flight ticket;irctc;book cab;book bus
drivelesson|Driving lesson|60|6|=|All your attention, the whole time|driving lesson;driving class;learn to drive;practise driving;driving practice
drivetest|Driving test|45|8|=|Being judged while you drive|driving test;driving exam;rto
lift|Take or fetch someone|60|3|~|Driving and waiting|airport;pick up from;drop at;drop to;railway station;give a lift
travelday|A travel day|480|8|!|Early start, queues and heavy bags|flight;travel day;fly to;fly home;journey;road trip;travel
`,
		"Whole days": `
munday|A day of debate or MUN|480|8|!|Thinking fast, in front of everyone|mun;model un;debate;debating;model united nations
hackathon|A hackathon day|600|8|!|Building under pressure, all day|hackathon;datathon;game jam
conference|A conference day|480|8|!|Hours of listening, and people everywhere|conference;summit day;symposium;convention;workshop
runevent|Run an event|480|8|!|Everything goes through you|organise event;organize event;run event;fest;college fest;coordinate event;host event;manage event
examday|A day with several exams|420|8|!|One exam after another|two exam;exams all day;exam day
`
	};
	// src/game/match.ts
	var SPELL = {
		practice: "practise",
		practicing: "practise",
		organize: "organise",
		organizing: "organise",
		apologize: "apologise",
		favor: "favour",
		prof: "professor",
		mum: "mom",
		mam: "mom",
		mama: "mom",
		papa: "dad",
		grandparents: "grandparent",
		exams: "exam",
		uni: "university",
		photos: "photo",
		pics: "photo",
		assignments: "assignment",
		emails: "email",
		mails: "email",
		mail: "email",
		docs: "document",
		ppts: "ppt",
		msg: "message",
		msgs: "message",
		txt: "text",
		tmrw: "tomorrow",
		groceries: "grocery",
		veggies: "vegetable",
		vegetables: "vegetable",
		fridge: "fridge",
		washroom: "bathroom",
		loo: "bathroom",
		telephone: "phone",
		bday: "birthday",
		revising: "revise",
		revision: "revision",
		vitamins: "vitamin",
		hw: "homework",
		gf: "girlfriend",
		bf: "boyfriend"
	};
	var SMALL = /* @__PURE__ */ new Set([
		"the",
		"a",
		"an",
		"my",
		"your",
		"to",
		"of",
		"for",
		"on",
		"in",
		"at",
		"and",
		"with",
		"some",
		"it",
		"this",
		"that",
		"is",
		"be",
		"more",
		"min",
		"mins",
		"minute",
		"hour",
		"hr",
		"hrs",
		"today",
		"tomorrow",
		"tonight",
		"am",
		"pm"
	]);
	/** Words that say little on their own: "Finish my essay" is about the essay. */
	var WEAK = new Set([
		"finish",
		"complete",
		"start",
		"open",
		"write",
		"read",
		"make",
		"work",
		"fix",
		"message",
		"text",
		"reply",
		"call",
		"email",
		"check",
		"buy",
		"order",
		"pay",
		"plan",
		"prepare",
		"review",
		"update",
		"learn",
		"help",
		"practise",
		"present",
		"draft",
		"game",
		"college",
		"class",
		"test",
		"app",
		"reading",
		"post",
		"pack",
		"chapter",
		"family",
		"exam",
		"article",
		"build",
		"talk",
		"meeting",
		"break",
		"project",
		"party"
	].map((w) => stemmed(w)));
	/** The bare word: "studying", "studies" and "study" all come out the same. */
	var stem = (raw) => stemmed(raw);
	function stemmed(raw) {
		let w = SPELL[raw] ?? raw;
		if (w.length <= 3) return w;
		if (/ies$/.test(w) && w.length > 4) w = w.slice(0, -3) + "y";
		else if (/(sh|ch|ss|x|z)es$/.test(w)) w = w.slice(0, -2);
		else if (/[^su]s$/.test(w)) w = w.slice(0, -1);
		const bare = /ing$/.test(w) && w.length > 5 ? w.slice(0, -3) : /ed$/.test(w) && w.length > 4 ? w.slice(0, -2) : w;
		if (bare !== w && /[aeiouy]/.test(bare)) w = /([bdgmnprt])\1$/.test(bare) ? bare.slice(0, -1) : bare;
		if (/e$/.test(w) && w.length > 3) w = w.slice(0, -1);
		return w.replace(/y$/, "i");
	}
	/** A title as bare words, in order. Emoji, punctuation and small words are left out. */
	function words(text) {
		const all = text.toLowerCase().normalize("NFKD").replace(/[\u0300-\u036f'’]/g, "").replace(/[^a-z0-9]+/g, " ").trim().split(" ").filter(Boolean);
		const kept = all.filter((w) => !SMALL.has(w) && !/^\d+$/.test(w));
		return (kept.length ? kept : all).map(stem);
	}
	/** The same thing written slightly differently gives the same text, so doing it twice in a day can be told. */
	var sameAs = (title) => words(title).join(" ").slice(0, 60) || title.trim().toLowerCase().slice(0, 60);
	function readList() {
		const out = [];
		for (const [group, text] of Object.entries(GROUPS)) for (const row of text.trim().split("\n")) {
			const [id, name, minutes, points, growth, why, list] = row.split("|");
			out.push({
				id,
				name,
				group,
				minutes: +minutes,
				points: +points,
				growth,
				why,
				phrases: phrasesOf(list)
			});
		}
		return out;
	}
	var phrasesOf = (list) => list.split(";").map((p) => words(p)).filter((p) => p.length);
	var KINDS = readList();
	function build(kinds, own) {
		const used = /* @__PURE__ */ new Map();
		for (const k of kinds) for (const p of k.phrases) for (const w of p) (used.get(w) ?? used.set(w, /* @__PURE__ */ new Set()).get(w)).add(k.id);
		const weight = new Map([...used].map(([w, ids]) => [w, (WEAK.has(w) ? .4 : 1) / Math.sqrt(ids.size)]));
		const find = /* @__PURE__ */ new Map();
		for (const kind of kinds) for (const phrase of [...kind.phrases, words(kind.name)]) {
			for (const w of phrase) if (!weight.has(w)) weight.set(w, .3);
			const key = phrase.reduce((a, b) => weight.get(b) > weight.get(a) ? b : a);
			(find.get(key) ?? find.set(key, []).get(key)).push({
				kind,
				phrase,
				own: own.has(kind.id)
			});
		}
		return {
			kinds,
			byId: new Map(kinds.map((k) => [k.id, k])),
			weight,
			find
		};
	}
	var plain = build(KINDS, /* @__PURE__ */ new Set());
	var lastOwn = "";
	var lastIndex = plain;
	/** The list with somebody's own prices and kinds in it. */
	function listFor(own) {
		const ids = Object.keys(own);
		if (!ids.length) return plain;
		const now = JSON.stringify(own);
		if (now === lastOwn) return lastIndex;
		const mine = /* @__PURE__ */ new Set();
		const kinds = KINDS.map((k) => {
			const o = own[k.id];
			if (!o) return k;
			return {
				...k,
				points: goodPoints(o.p) ?? k.points,
				minutes: o.m && o.m > 0 ? o.m : k.minutes,
				why: o.why || k.why,
				phrases: o.words?.length ? [...k.phrases, ...o.words.map(words).filter((p) => p.length)] : k.phrases
			};
		});
		for (const id of ids) {
			const o = own[id];
			if (plain.byId.has(id) || !o.name || !o.words?.length || !goodPoints(o.p)) continue;
			mine.add(id);
			kinds.push({
				id,
				name: o.name,
				group: "Yours",
				minutes: o.m && o.m > 0 ? o.m : 30,
				points: goodPoints(o.p),
				growth: "~",
				why: o.why ?? "",
				phrases: o.words.map(words).filter((p) => p.length)
			});
		}
		lastOwn = now;
		return lastIndex = build(kinds, mine);
	}
	var goodPoints = (p) => typeof p === "number" && Number.isFinite(p) && p >= 1 && p <= 10 ? Math.round(p) : void 0;
	var found = /* @__PURE__ */ new WeakMap();
	function match(title, index = plain) {
		const seen = found.get(index) ?? found.set(index, /* @__PURE__ */ new Map()).get(index);
		const known = seen.get(title);
		if (known !== void 0) return known ?? void 0;
		const kind = look(title, index);
		if (seen.size > 5e3) seen.clear();
		seen.set(title, kind ?? null);
		return kind;
	}
	function look(title, index) {
		const t = words(title);
		if (!t.length) return void 0;
		const has = /* @__PURE__ */ new Map();
		t.forEach((w, i) => has.has(w) || has.set(w, i));
		let best;
		let top = 0;
		for (const w of has.keys()) for (const { kind, phrase, own } of index.find.get(w) ?? []) {
			if (!phrase.every((p) => has.has(p))) continue;
			let score = (phrase.length - 1) * .35 + (own ? .5 : 0);
			for (const p of phrase) score += index.weight.get(p);
			const at = phrase.map((p) => has.get(p));
			if (at.length > 1 && at.every((x, i) => !i || x === at[i - 1] + 1)) score += .2;
			const first = Math.min(...at);
			score += first === 0 ? WEAK.has(t[0]) ? .1 : .3 : .12 / (1 + first);
			if (score > top + 1e-9) {
				top = score;
				best = kind;
			}
		}
		return best;
	}
	var clamp = (n) => Math.min(10, Math.max(1, Math.round(n)));
	/** What a kind is worth at a given length. */
	function pointsAt(kind, minutes) {
		if (kind.growth === "=") return kind.points;
		const normal = kind.growth === "!" ? 120 : kind.minutes;
		return clamp(kind.points * Math.pow(Math.max(1, minutes) / normal, .6));
	}
	/** A rough price for something that isn't on the list. */
	var roughPoints = (minutes) => clamp(4 * Math.pow(Math.max(1, minutes) / 30, .4));
	// src/game/worldNames.ts
	var WORLDS = [
		[
			"Garden",
			0,
			0
		],
		[
			"Ocean",
			0,
			0
		],
		[
			"Jungle",
			0,
			0
		],
		[
			"Meadow",
			0,
			0
		],
		[
			"Maple",
			0,
			0
		],
		[
			"Bloom",
			0,
			0
		],
		[
			"Lagoon",
			0,
			0
		],
		[
			"Lavender",
			0,
			0
		],
		[
			"Marsh",
			0,
			0
		],
		[
			"Terrace",
			0,
			0
		],
		[
			"Savanna",
			0,
			0
		],
		[
			"Mossy",
			0,
			0
		],
		[
			"Frost",
			1,
			1
		],
		[
			"Floe",
			1,
			1
		],
		[
			"Snowdrift",
			1,
			1
		],
		[
			"Glacier",
			1,
			1
		],
		[
			"Tundra",
			1,
			1
		],
		[
			"Icicle",
			1,
			1
		],
		[
			"Dune",
			2,
			2
		],
		[
			"Canyon",
			2,
			2
		],
		[
			"Terracotta",
			2,
			2
		],
		[
			"Oasis",
			2,
			2
		],
		[
			"Salt",
			2,
			2
		],
		[
			"Crater",
			2,
			2
		],
		[
			"Ember",
			3,
			3
		],
		[
			"Magma",
			3,
			3
		],
		[
			"Ash",
			3,
			3
		],
		[
			"Sunstone",
			3,
			3
		],
		[
			"Basalt",
			3,
			3
		],
		[
			"Geyser",
			3,
			3
		],
		[
			"Opal",
			4,
			4
		],
		[
			"Storm",
			4,
			4
		],
		[
			"Peach",
			4,
			4
		],
		[
			"Mint",
			4,
			4
		],
		[
			"Candy",
			4,
			4
		],
		[
			"Vortex",
			4,
			4
		],
		[
			"Nimbus",
			4,
			4
		],
		[
			"Amethyst",
			5,
			5
		],
		[
			"Rose quartz",
			5,
			5
		],
		[
			"Jade",
			5,
			5
		],
		[
			"Marble",
			5,
			5
		],
		[
			"Prism",
			5,
			5
		],
		[
			"Shard",
			5,
			5
		],
		[
			"Mushroom",
			6,
			6
		],
		[
			"Coral",
			6,
			6
		],
		[
			"Honeycomb",
			6,
			6
		],
		[
			"Cotton",
			6,
			6
		],
		[
			"Patchwork",
			6,
			6
		],
		[
			"Yarn",
			6,
			6
		],
		[
			"Cake",
			6,
			6
		],
		[
			"Dragon",
			6,
			6
		],
		[
			"Posy",
			6,
			6
		],
		[
			"Bubblegum",
			6,
			6
		],
		[
			"Shell",
			6,
			6
		],
		[
			"Pearl",
			7,
			5
		],
		[
			"Bubble",
			7,
			0
		],
		[
			"Twin",
			7,
			0
		],
		[
			"Galaxy",
			7,
			4
		],
		[
			"Geode",
			7,
			5
		],
		[
			"Nightbloom",
			7,
			0
		]
	];
	/** What each family's eight stages are called. */
	var STAGES = [
		[
			"Dust",
			"Molten",
			"Bare rock",
			"First water",
			"Air and clouds",
			"Life",
			"Lights",
			"Finished"
		],
		[
			"Frost dust",
			"Snowball",
			"Frozen shell",
			"First cracks",
			"Ice sheets",
			"Snow clouds",
			"Northern lights",
			"Finished"
		],
		[
			"Sand dust",
			"Molten",
			"Bare rock",
			"First colours",
			"Painted land",
			"Dust clouds",
			"Campfires",
			"Finished"
		],
		[
			"Ember dust",
			"Molten",
			"Black crust",
			"Lava springs",
			"Lava rivers",
			"Ash clouds",
			"Night glow",
			"Finished"
		],
		[
			"Star dust",
			"Small core",
			"Haze",
			"First bands",
			"Storms",
			"The great eye",
			"Lightning",
			"Finished"
		],
		[
			"Violet dust",
			"Molten",
			"Dull rock",
			"First crystals",
			"Crystal fields",
			"All crystal",
			"Inner light",
			"Finished"
		],
		[
			"Seed dust",
			"The seed",
			"Soft soil",
			"First sprouts",
			"Spreading",
			"In full bloom",
			"Glowing spores",
			"Finished"
		]
	];
	var hash = (text) => {
		let a = 0xdeadbeef;
		let b = 0x41c6ce57;
		for (const ch of text) {
			const c = ch.codePointAt(0);
			a = Math.imul(a ^ c, 0x9e3779b1);
			b = Math.imul(b ^ c, 0x5f356495);
		}
		a = Math.imul(a ^ a >>> 16, 0x85ebca6b) ^ Math.imul(b ^ b >>> 13, 0xc2b2ae35);
		b = Math.imul(b ^ b >>> 16, 0x85ebca6b) ^ Math.imul(a ^ a >>> 13, 0xc2b2ae35);
		return [a >>> 0, b >>> 0];
	};
	var luck = ([a, b]) => {
		let c = 0x9e3779b9;
		let d = 1;
		const next = () => {
			a |= 0;
			b |= 0;
			c |= 0;
			d |= 0;
			const t = (a + b | 0) + d | 0;
			d = d + 1 | 0;
			a = b ^ b >>> 9;
			b = c + (c << 3) | 0;
			c = c << 21 | c >>> 11;
			c = c + t | 0;
			return (t >>> 0) / 4294967296;
		};
		for (let i = 0; i < 12; i++) next();
		return next;
	};
	var NAME = [
		[
			"Lu",
			"Mi",
			"Or",
			"Ne",
			"Sa",
			"Vi",
			"Ae",
			"Po",
			"Ki",
			"Zo",
			"E",
			"U",
			"Ta",
			"Bo",
			"Fe",
			"Io",
			"Ya",
			"Ru"
		],
		[
			"ra",
			"lo",
			"ne",
			"mi",
			"va",
			"be",
			"li",
			"su",
			"no",
			"pi",
			"do",
			"wa",
			"ke",
			"lu"
		],
		[
			"",
			"",
			"ra",
			"lis",
			"na",
			"ven",
			"mo",
			"ris",
			"bel",
			"to",
			"wen",
			"ka"
		]
	];
	var CHANCES = [
		30,
		11,
		11,
		10,
		11,
		10,
		13,
		4
	];
	/** The name and kind of world that a planet's word grows into. */
	function worldOf(word) {
		const r = luck(hash(word.trim().toLowerCase()));
		const one = (list) => list[Math.floor(r() * list.length)];
		const name = one(NAME[0]) + one(NAME[1]) + one(NAME[2]);
		let q = r() * 100;
		let fam = 0;
		while (fam < 7 && q >= CHANCES[fam]) q -= CHANCES[fam++];
		const type = one(WORLDS.map((_, i) => i).filter((i) => WORLDS[i][1] === fam));
		return {
			name,
			type,
			world: WORLDS[type][0],
			stages: STAGES[WORLDS[type][2]]
		};
	}
	/** What probes can find: a short name, its name at each of its three sizes, and 1 if it hangs in the sky. (planet/finds.js) */
	var FINDS = {
		village: [
			"Village",
			"A few huts",
			"A village",
			"A town",
			0
		],
		lighthouse: [
			"Lighthouse",
			"A little lighthouse",
			"A tall lighthouse",
			"A great lighthouse",
			0
		],
		harbour: [
			"Harbour",
			"A little jetty",
			"A harbour",
			"A busy harbour",
			0
		],
		castle: [
			"Castle",
			"A lonely tower",
			"A castle",
			"A palace",
			0
		],
		mills: [
			"Windmills",
			"A windmill",
			"Three windmills",
			"A row of windmills",
			0
		],
		observatory: [
			"Observatory",
			"A stargazer’s dome",
			"An observatory",
			"A sky school",
			0
		],
		dome: [
			"Glass garden",
			"A glass garden",
			"Two glass gardens",
			"A garden city",
			0
		],
		treehouse: [
			"Treehouse",
			"A treehouse",
			"Two treehouses",
			"A treetop village",
			0
		],
		ruins: [
			"Temple",
			"Old ruins",
			"A lost temple",
			"A great temple",
			0
		],
		pyramids: [
			"Pyramids",
			"A small pyramid",
			"Two pyramids",
			"Great pyramids",
			0
		],
		camp: [
			"Camp",
			"A tent and a fire",
			"A camp",
			"A big camp",
			0
		],
		dish: [
			"Listening dish",
			"A listening dish",
			"Two listening dishes",
			"A listening station",
			0
		],
		train: [
			"Train",
			"A toy train",
			"A longer train",
			"A grand railway",
			0
		],
		fair: [
			"Fair",
			"A Ferris wheel",
			"A small fair",
			"A grand fair",
			0
		],
		parasols: [
			"Beach",
			"A beach umbrella",
			"A sunny beach",
			"A busy beach",
			0
		],
		kites: [
			"Kites",
			"A kite",
			"Three kites",
			"A kite festival",
			0
		],
		maze: [
			"Maze",
			"A small maze",
			"A hedge maze",
			"A great maze",
			0
		],
		boats: [
			"Boats",
			"Two little boats",
			"Sailing boats",
			"A regatta",
			0
		],
		submarine: [
			"Submarine",
			"A little submarine",
			"Two submarines",
			"A submarine crew",
			0
		],
		balloons: [
			"Balloons",
			"A hot-air balloon",
			"Three balloons",
			"A balloon festival",
			0
		],
		airship: [
			"Airship",
			"An airship",
			"Two airships",
			"An airship fleet",
			0
		],
		rover: [
			"Rover",
			"A little rover",
			"Two rovers",
			"A rover team",
			0
		],
		sheep: [
			"Sheep",
			"Three sheep",
			"A flock of sheep",
			"A big flock",
			0
		],
		penguins: [
			"Penguins",
			"Two penguins",
			"A penguin family",
			"A penguin colony",
			0
		],
		camels: [
			"Camels",
			"A camel",
			"A caravan",
			"A long caravan",
			0
		],
		longneck: [
			"Long-neck",
			"A baby long-neck",
			"A gentle long-neck",
			"A long-neck family",
			0
		],
		snails: [
			"Snails",
			"A giant snail",
			"Two giant snails",
			"A snail parade",
			0
		],
		blobs: [
			"Blobs",
			"A cheerful blob",
			"Three blobs",
			"A blob party",
			0
		],
		crabs: [
			"Crabs",
			"A shy crab",
			"A few crabs",
			"A crab parade",
			0
		],
		turtles: [
			"Turtles",
			"A sea turtle",
			"Two sea turtles",
			"A turtle family",
			0
		],
		whales: [
			"Whales",
			"A lone whale",
			"Two whales",
			"A family of whales",
			0
		],
		serpent: [
			"Sea serpent",
			"A shy sea serpent",
			"A long sea serpent",
			"Two sea serpents",
			0
		],
		jellies: [
			"Jellies",
			"Two floating jellies",
			"Floating jellies",
			"A glowing swarm",
			0
		],
		rays: [
			"Sky rays",
			"A sky ray",
			"Three sky rays",
			"A school of sky rays",
			0
		],
		birds: [
			"Birds",
			"A few birds",
			"A flock of birds",
			"A sky full of birds",
			0
		],
		egg: [
			"Egg",
			"A mysterious egg",
			"A cracked egg",
			"A baby dragon",
			0
		],
		tree: [
			"Great tree",
			"A curious sapling",
			"A great tree",
			"The oldest tree",
			0
		],
		mushrooms: [
			"Mushrooms",
			"Giant mushrooms",
			"A mushroom grove",
			"A mushroom forest",
			0
		],
		flowers: [
			"Flowers",
			"A flower patch",
			"Flower fields",
			"A sea of flowers",
			0
		],
		cacti: [
			"Cactus garden",
			"A flowering cactus",
			"A cactus garden",
			"A cactus forest",
			0
		],
		coral: [
			"Coral",
			"A coral patch",
			"A coral garden",
			"A great reef",
			0
		],
		lake: [
			"Lake",
			"A hidden pond",
			"A lake",
			"A great lake",
			0
		],
		springs: [
			"Hot springs",
			"A warm spring",
			"Hot springs",
			"Steaming springs",
			0
		],
		falls: [
			"Waterfall",
			"A little waterfall",
			"A waterfall",
			"A great waterfall",
			0
		],
		volcano: [
			"Volcano",
			"A baby volcano",
			"A volcano",
			"A mighty volcano",
			0
		],
		island: [
			"Island",
			"A new islet",
			"A new island",
			"An island with palms",
			0
		],
		crystals: [
			"Crystal peaks",
			"A crystal spire",
			"Crystal peaks",
			"A crystal crown",
			0
		],
		geode: [
			"Geode",
			"A small geode",
			"An open geode",
			"A giant geode",
			0
		],
		arch: [
			"Stone arch",
			"A stone arch",
			"Two stone arches",
			"A row of arches",
			0
		],
		skyland: [
			"Floating islands",
			"A floating island",
			"Two floating islands",
			"Floating islands",
			0
		],
		cloudcity: [
			"Cloud city",
			"A cloud house",
			"A cloud village",
			"A cloud city",
			0
		],
		rainbow: [
			"Rainbow",
			"A small rainbow",
			"A rainbow",
			"A double rainbow",
			0
		],
		stones: [
			"Stone circle",
			"Standing stones",
			"A stone circle",
			"A glowing circle",
			0
		],
		faces: [
			"Stone faces",
			"A stone face",
			"Three stone faces",
			"A row of stone faces",
			0
		],
		fossil: [
			"Fossil",
			"A strange bone",
			"A buried skeleton",
			"A giant skeleton",
			0
		],
		gate: [
			"Star gate",
			"A strange gate",
			"A humming gate",
			"A star gate",
			0
		],
		floating: [
			"Floating stones",
			"Floating stones",
			"A ring of stones",
			"A stone halo",
			0
		],
		lanterns: [
			"Lanterns",
			"Floating lanterns",
			"A lantern trail",
			"A lantern festival",
			0
		],
		snowmen: [
			"Snowmen",
			"A snowman",
			"Three snowmen",
			"A snowman party",
			0
		],
		comet: [
			"Comet",
			"A comet",
			"A bright comet",
			"Three comets",
			1
		],
		moon: [
			"New moon",
			"A tiny new moon",
			"A new moon",
			"A big new moon",
			1
		],
		aurora: [
			"Northern lights",
			"Faint northern lights",
			"Northern lights",
			"A crown of northern lights",
			1
		],
		station: [
			"Space station",
			"A little satellite",
			"A space station",
			"A great space station",
			1
		],
		meteors: [
			"Shooting stars",
			"A shooting star",
			"Shooting stars",
			"A meteor shower",
			1
		],
		sun: [
			"Tiny sun",
			"A tiny sun",
			"A small sun",
			"A second sun",
			1
		],
		belt: [
			"Asteroid belt",
			"A few space rocks",
			"An asteroid belt",
			"A thick asteroid belt",
			1
		],
		stars: [
			"Constellation",
			"Three linked stars",
			"A constellation",
			"Three constellations",
			1
		],
		spacewhale: [
			"Space whales",
			"A space whale",
			"Two space whales",
			"A space whale family",
			1
		],
		rocket: [
			"Rockets",
			"A little rocket",
			"Two rockets",
			"A rocket fleet",
			1
		],
		visitors: [
			"Visitors",
			"A curious visitor",
			"Two visitors",
			"A friendly fleet",
			1
		]
	};
	// \0@oxc-project+runtime@0.162.0/helpers/esm/typeof.js
	function _typeof(o) {
		"@babel/helpers - typeof";
		return _typeof = "function" == typeof Symbol && "symbol" == typeof Symbol.iterator ? function(o) {
			return typeof o;
		} : function(o) {
			return o && "function" == typeof Symbol && o.constructor === Symbol && o !== Symbol.prototype ? "symbol" : typeof o;
		}, _typeof(o);
	}
	// \0@oxc-project+runtime@0.162.0/helpers/esm/toPrimitive.js
	function toPrimitive(t, e) {
		if ("object" != _typeof(t) || !t) return t;
		var r;
		if ("undefined" != typeof Symbol && void 0 !== (r = t[Symbol.toPrimitive])) {
			var i = r.call(t, e || "default");
			if ("object" != _typeof(i)) return i;
			throw new TypeError("@@toPrimitive must return a primitive value.");
		}
		return ("string" === e ? String : Number)(t);
	}
	// \0@oxc-project+runtime@0.162.0/helpers/esm/toPropertyKey.js
	function toPropertyKey(t) {
		var i = toPrimitive(t, "string");
		return "symbol" == _typeof(i) ? i : i + "";
	}
	// \0@oxc-project+runtime@0.162.0/helpers/esm/defineProperty.js
	function _defineProperty(e, r, t) {
		return (r = toPropertyKey(r)) in e ? Object.defineProperty(e, r, {
			value: t,
			enumerable: !0,
			configurable: !0,
			writable: !0
		}) : e[r] = t, e;
	}
	// src/game/rules.ts
	var DAY = 864e5;
	var at = (key) => Date.UTC(+key.slice(0, 4), +key.slice(5, 7) - 1, +key.slice(8, 10));
	var plusDays = (key, n) => new Date(at(key) + n * DAY).toISOString().slice(0, 10);
	var daysBetween = (a, b) => Math.round((at(b) - at(a)) / DAY);
	var isDay = (v) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v);
	/** The Monday of that day's week. */
	var weekOf = (key) => plusDays(key, -((new Date(at(key)).getUTCDay() + 6) % 7));
	var localDay = (iso) => {
		const d = new Date(iso);
		return Number.isNaN(d.getTime()) ? "" : `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
	};
	var num = (v) => typeof v === "number" && Number.isFinite(v) ? v : void 0;
	var text = (v) => typeof v === "string" ? v : "";
	var rec = (v) => v && typeof v === "object" && !Array.isArray(v) ? v : void 0;
	var between = (lo, n, hi) => Math.min(hi, Math.max(lo, n));
	function same$1(a, b) {
		if (a === b) return true;
		if (typeof a !== "object" || typeof b !== "object" || !a || !b || Array.isArray(a) !== Array.isArray(b)) return false;
		const ka = Object.keys(a);
		const kb = Object.keys(b);
		return ka.length === kb.length && ka.every((k) => k in b && same$1(a[k], b[k]));
	}
	/** Good days that each level takes. After these, five each. */
	var FIRST_LEVELS = [
		.5,
		1,
		2,
		3
	];
	var levelNeeds = (n) => FIRST_LEVELS[n - 1] ?? 5;
	/** One day counts for a day and a half at most. */
	var TOP_DAY = 1.5;
	var LOW = .33;
	var HIGH = 1.33;
	var STEP = .06;
	/** How many at once. A planet's own big steps count apart from other moons. */
	var LIMITS = {
		planets: 2,
		moons: 3,
		steps: 8,
		comets: 3
	};
	/** Where each stage starts, on the drawing's own scale from 0 to 100. */
	var STAGE_AT = [
		0,
		12,
		25,
		38,
		52,
		65,
		79,
		94,
		100
	];
	/** The game's records, sorted out by what they are. */
	var Book = class {
		constructor(input) {
			_defineProperty(this, "input", void 0);
			_defineProperty(this, "by", {});
			_defineProperty(this, "earns", /* @__PURE__ */ new Map());
			_defineProperty(this, "index", void 0);
			this.input = input;
			for (const [key, value] of Object.entries(input.game)) this.put(key, value);
			const own = {};
			for (const [id, v] of this.all("type")) if (rec(v)) own[id] = v;
			this.index = listFor(own);
		}
		put(key, value) {
			var _this$by;
			const cut = key.indexOf("/");
			if (cut < 0) return;
			const kind = key.slice(0, cut);
			const id = key.slice(cut + 1);
			if (kind === "earn") return this.earn(id, value);
			const map = (_this$by = this.by)[kind] ?? (_this$by[kind] = /* @__PURE__ */ new Map());
			if (value === null || value === void 0) map.delete(id);
			else map.set(id, value);
		}
		earn(id, value) {
			const [day, task] = [id.slice(0, 10), id.slice(11)];
			const o = rec(value);
			const list = this.earns.get(day) ?? this.earns.set(day, /* @__PURE__ */ new Map()).get(day);
			const p = o && num(o.p);
			if (!o || p === void 0 || p < 0 || !isDay(day)) return void list.delete(task);
			const e = {
				id: task,
				p: Math.min(10, Math.round(p)),
				n: text(o.n),
				m: num(o.m) ?? 0,
				rec: o
			};
			if (o.k) e.k = text(o.k);
			if (o.r) e.r = true;
			if (o.b) e.b = true;
			if (num(o.f)) e.f = num(o.f);
			if (num(o.s) !== void 0) e.s = between(0, num(o.s), 1);
			if (o.g) e.g = text(o.g);
			if (o.said) e.said = text(o.said);
			if (num(o.t) !== void 0) e.t = num(o.t);
			list.set(task, e);
		}
		all(kind) {
			return this.by[kind] ?? /* @__PURE__ */ new Map();
		}
		get(kind, id) {
			return rec(this.all(kind).get(id));
		}
		has(kind, id) {
			return this.all(kind).has(id);
		}
		/** The first day of the game. Two devices that both started it agree on the earlier one. */
		get start() {
			let first;
			for (const id of this.all("game").keys()) if (id.startsWith("start/") && isDay(id.slice(6)) && (!first || id.slice(6) < first)) first = id.slice(6);
			return first;
		}
		price(t) {
			const kind = match(t.title, this.index);
			const long = t.minutes >= 300 && !t.repeats;
			const o = this.get("price", t.id);
			const p = o && goodPoints(o.p);
			if (o && p && (o.t === void 0 || o.t === sameAs(t.title)) && (num(o.m) === void 0 || Math.abs(num(o.m) - t.minutes) <= Math.max(5, num(o.m) * .25))) {
				const by = o.by === "claude" || o.by === "you" ? o.by : "gemini";
				return {
					p,
					by,
					why: text(o.why),
					rough: by === "gemini",
					big: !!o.big && long,
					...kind ? { kind: kind.id } : {},
					...kind?.growth === "!" && !t.repeats && !long ? { couldFill: true } : {}
				};
			}
			const extra = (num(this.all("moved").get(t.id)) ?? 0) >= 3 ? 1 : 0;
			if (kind) return {
				p: Math.min(10, pointsAt(kind, t.minutes) + extra),
				by: "list",
				why: kind.why,
				rough: false,
				big: kind.growth === "!" && long,
				kind: kind.id,
				...kind.growth === "!" && !t.repeats && !long ? { couldFill: true } : {}
			};
			return {
				p: Math.min(10, roughPoints(t.minutes) + extra),
				by: "guess",
				why: "",
				rough: true,
				big: false
			};
		}
		/** What a day paid: every task, half for doing the same thing again, and two for getting started. */
		points(day) {
			const list = [...this.earns.get(day)?.values() ?? []].filter((e) => e.p > 0).sort((a, b) => b.p - a.p || (a.id < b.id ? -1 : 1));
			const seen = /* @__PURE__ */ new Set();
			let points = list.length ? 2 : 0;
			for (const e of list) {
				points += e.n && seen.has(e.n) ? Math.ceil(e.p / 2) : e.p;
				if (e.n) seen.add(e.n);
			}
			return {
				points,
				count: list.length,
				big: list.some((e) => e.b && e.s === void 0)
			};
		}
		/** Days on a break from that day until today. */
		rested(since) {
			if (!this.all("rest").size) return 0;
			let n = 0;
			for (let d = since, i = 0; d < this.input.today && i < 2e3; d = plusDays(d, 1), i++) if (this.resting(d)) n++;
			return n;
		}
		resting(day) {
			for (const [from, v] of this.all("rest")) {
				const to = rec(v)?.to;
				if (isDay(from) && day >= from && (!isDay(to) || day <= to)) return true;
			}
			return false;
		}
	};
	var itemMinutes = (i) => i.minutes && i.minutes > 0 ? i.minutes : 15;
	function replay(book, until) {
		const { start } = book;
		const out = [];
		if (!start || start > until) return out;
		const recent = [];
		let fair = .8;
		let last = 1;
		let pushes = 0;
		let after = false;
		for (let day = start, n = 0; day <= until && n < 4e3; day = plusDays(day, 1), n++) {
			const { points, count, big } = book.points(day);
			while (recent.length && daysBetween(recent[0].day, day) > 28) recent.shift();
			const normal = recent.length < 3 ? 8 : recent.reduce((s, r) => s + r.points, 0) / recent.length;
			const base = normal * fair;
			const set = book.get("bar", day);
			const asked = set && num(set.p);
			const mood = book.input.moods[plusDays(day, -1)]?.mood;
			let share = asked && asked > 0 ? asked / base : between(.4, last, 1.1) * (mood !== void 0 && mood <= 1 ? .75 : 1);
			if (pushes >= 2) share = Math.min(1, share);
			if (after) share = LOW;
			share = between(LOW, share, HIGH);
			let bar = Math.max(3, Math.round(base * share));
			if (book.has("cut", day)) bar = Math.max(2, Math.round(bar * 2 / 3));
			const gain = big ? TOP_DAY : Math.min(TOP_DAY, points / bar);
			const mode = share > 1.1 ? "push" : share < .7 ? "rough" : "normal";
			out.push({
				day,
				points,
				count,
				bar,
				gain,
				big,
				mode,
				resting: book.resting(day)
			});
			pushes = mode === "push" ? pushes + 1 : 0;
			after = big;
			if (count && !big) {
				fair = between(.35, fair * Math.exp(STEP * (points >= bar ? .30000000000000004 : -.7)), 1.6);
				last = .5 * last + .5 * Math.min(1.3, points / normal);
				recent.push({
					day,
					points
				});
			} else if (!big && !book.resting(day)) last = .7 * last + .15;
		}
		return out;
	}
	/** Half a good day for each short goal, for three a week at most. */
	function cometDays(book, today) {
		const weeks = /* @__PURE__ */ new Map();
		for (const [id, v] of book.all("end")) {
			const o = rec(v);
			if (o?.how !== "done" || !isDay(o.day) || o.day > today || book.get("goal", id)?.kind !== "comet") continue;
			const w = weekOf(o.day);
			weeks.set(w, Math.min(LIMITS.comets, (weeks.get(w) ?? 0) + 1));
		}
		return [...weeks.values()].reduce((s, n) => s + n * .5, 0);
	}
	function levelFor(sum) {
		let n = 0;
		let need = levelNeeds(1);
		while (sum + 1e-9 >= need && n < 2e3) {
			n++;
			need += levelNeeds(n + 1);
		}
		return n;
	}
	var reachedAt = (n) => Array.from({ length: n }, (_, i) => levelNeeds(i + 1)).reduce((a, b) => a + b, 0);
	var topLevel = (book) => [...book.all("level").keys()].reduce((m, k) => Math.max(m, /^\d+$/.test(k) ? +k : 0), 0);
	var stageOf = (progress, worked, done) => done ? 8 : progress >= 70 ? 7 : progress >= 45 ? 6 : progress >= 25 ? 5 : progress >= 10 || worked >= 10 ? 4 : worked >= 5 ? 3 : worked >= 2 ? 2 : 1;
	function goalViews(book) {
		const { today } = book.input;
		const out = /* @__PURE__ */ new Map();
		const goals = [...book.all("goal")].filter(([, v]) => rec(v) && text(rec(v).title));
		const parent = new Map(goals.map(([id, g]) => [id, text(g.of)]));
		const linked = /* @__PURE__ */ new Map();
		for (const [task, goal] of book.all("link")) if (typeof goal === "string") (linked.get(goal) ?? linked.set(goal, []).get(goal)).push(task);
		const known = new Map(book.input.tasks.map((t) => [t.id, t]));
		const work = /* @__PURE__ */ new Map();
		for (const [day, list] of book.earns) for (const e of list.values()) {
			if (!e.g || e.p <= 0) continue;
			for (const id of /* @__PURE__ */ new Set([e.g, parent.get(e.g) || e.g])) {
				const w = work.get(id) ?? work.set(id, {
					days: /* @__PURE__ */ new Set(),
					minutes: 0,
					recent: 0
				}).get(id);
				const m = num(book.all("time").get(`${day}|${e.id}`)) ?? e.m * (e.s ?? 1);
				w.days.add(day);
				w.minutes += m;
				if (daysBetween(day, today) < 28) w.recent += m;
			}
		}
		const make = (id, g) => {
			const end = book.get("end", id);
			const state = [
				"done",
				"asleep",
				"flown"
			].includes(text(end?.how)) ? end.how : "on";
			const w = work.get(id) ?? {
				days: /* @__PURE__ */ new Set(),
				minutes: 0,
				recent: 0
			};
			const kind = ["moon", "comet"].includes(text(g.kind)) ? g.kind : "planet";
			const measure = ["count", "habit"].includes(text(g.measure)) ? g.measure : "finish";
			const made = isDay(g.made) ? g.made : today;
			const view = {
				id,
				title: text(g.title),
				emoji: text(g.emoji) || "🪐",
				kind,
				measure,
				made,
				state,
				progress: 0,
				hours: Math.round(w.minutes / 6) / 10,
				late: false,
				worked: w.days.size,
				tasks: (linked.get(id) ?? []).filter((t) => known.has(t))
			};
			if (isDay(g.due)) view.due = plusDays(g.due, book.rested(isDay(g.dueSet) ? g.dueSet : made));
			if (isDay(end?.day)) view.ended = end.day;
			if (text(g.of)) view.of = text(g.of);
			if (num(g.share)) view.share = num(g.share);
			const last = [...w.days].filter((d) => d <= today).sort().pop();
			if (last) view.last = last;
			const target = Math.max(1, Math.round(num(g.target) ?? 1));
			const said = book.get("far", id);
			if (kind === "comet") {
				const to = view.due ?? plusDays(weekOf(made), 6);
				view.due = to;
				let n = 0;
				for (const [day, list] of book.earns) if (day >= made && day <= to) {
					for (const e of list.values()) if (e.g === id && e.s === void 0) n++;
				}
				view.count = Math.min(target, n + tallies(book, id));
				view.target = target;
				view.progress = view.count / target * 100;
			} else if (measure === "count") {
				view.count = tallies(book, id);
				view.target = target;
				if (text(g.unit)) view.unit = text(g.unit);
				view.progress = view.count / target * 100;
			} else if (measure === "habit") {
				const per = between(1, Math.round(num(g.per) ?? 3), 7);
				const weeks = /* @__PURE__ */ new Map();
				for (const d of w.days) if (d >= made) weeks.set(weekOf(d), (weeks.get(weekOf(d)) ?? 0) + 1);
				view.per = per;
				view.count = [...weeks.values()].filter((n) => n >= per).length;
				view.target = target;
				view.unit = "good weeks";
				view.progress = view.count / target * 100;
			} else if (said && num(said.done) !== void 0) view.progress = num(said.done);
			if (said && num(said.done) !== void 0) view.judged = {
				by: text(said.by) || "claude",
				why: text(said.why),
				day: isDay(said.day) ? said.day : made
			};
			if (state === "done") view.progress = 100;
			view.progress = between(0, view.progress, 100);
			return view;
		};
		for (const [id, g] of goals) out.set(id, make(id, g));
		for (const v of out.values()) {
			if (v.kind !== "planet") continue;
			const moons = [...out.values()].filter((m) => m.kind === "moon" && m.of === v.id && m.state !== "asleep" && m.share);
			if (v.measure === "finish" && moons.length && v.state !== "done" && v.judged?.by !== "you") {
				const total = Math.max(100, moons.reduce((s, m) => s + m.share, 0));
				v.progress = between(0, moons.reduce((s, m) => s + m.share * m.progress / 100, 0) * (100 / total), 100);
			}
		}
		for (const v of out.values()) {
			const said = book.get("far", v.id);
			const w = work.get(v.id);
			const fresh = said && isDay(said.day) && daysBetween(said.day, today) <= 10;
			if (v.state === "on" && v.kind !== "comet") {
				const left = fresh && num(said.left) !== void 0 ? num(said.left) : v.progress >= 5 && v.hours >= 2 ? v.hours * (100 - v.progress) / v.progress : void 0;
				if (left !== void 0) {
					v.left = left >= 20 ? Math.round(left / 5) * 5 : Math.round(left);
					const weeks = Math.min(4, Math.max(1, (daysBetween(v.made, today) + 1) / 7));
					const pace = (w?.recent ?? 0) / 60 / weeks;
					if (fresh && isDay(said.from) && isDay(said.to)) [v.from, v.to] = [said.from, said.to];
					else if (pace > .2) {
						const days = left / pace * 7;
						const wide = .15 + .45 * (1 - v.progress / 100);
						if (days < 3650) [v.from, v.to] = [plusDays(today, Math.max(1, Math.round(days * (1 - wide * .6)))), plusDays(today, Math.max(2, Math.round(days * (1 + wide))))];
					}
					v.late = !!(v.due && v.from && v.from > v.due);
				}
			}
			v.progress = Math.round(v.progress);
		}
		return out;
	}
	var tallies = (book, goal) => [...book.all("tally").keys()].filter((k) => k.startsWith(goal + "/")).length;
	/** The highest stage a planet has reached. It never goes back. */
	var stageReached = (book, id) => [...book.all("stage").keys()].reduce((m, k) => k.startsWith(id + "/") ? Math.max(m, +k.slice(id.length + 1) || 0) : m, 1);
	function planetView(book, v) {
		const { today } = book.input;
		const word = text(book.get("goal", v.id)?.word) || v.title;
		const w = worldOf(word);
		const now = stageOf(v.progress, v.worked, v.state === "done");
		const stage = Math.max(now, stageReached(book, v.id));
		const part = [
			v.worked / 2,
			(v.worked - 2) / 3,
			Math.max((v.worked - 5) / 5, v.progress / 10),
			v.progress / 25,
			(v.progress - 25) / 20,
			(v.progress - 45) / 25,
			(v.progress - 70) / 30,
			1
		][stage - 1];
		const grown = stage === 8 ? 100 : STAGE_AT[stage - 1] + (STAGE_AT[stage] - STAGE_AT[stage - 1]) * .92 * (now < stage ? 0 : between(0, part, 1));
		const days = (n) => `${n - v.worked} more ${n - v.worked === 1 ? "day" : "days"} of work`;
		const next = [
			days(2),
			days(5),
			`at 10%, or after ${days(10)}`,
			"at 25%",
			"at 45%",
			"at 70%",
			"when you say it’s done",
			""
		][stage - 1];
		let idle = 0;
		const since = [
			v.last,
			v.made,
			text(book.get("goal", v.id)?.woke)
		].filter(isDay).sort().pop();
		for (let d = plusDays(since, 1); d <= today && idle < 7; d = plusDays(d, 1)) if (!book.resting(d)) idle++;
		const finds = [];
		for (const [, v2] of [...book.all("probe")].sort(([a, x], [b, y]) => (num(rec(x)?.at) ?? 0) - (num(rec(y)?.at) ?? 0) || (a < b ? -1 : 1))) {
			const o = rec(v2);
			if (!o || o.g !== v.id || !text(o.k) || !Array.isArray(o.d)) continue;
			const old = finds.find((f) => f.k === o.k);
			const day = isDay(o.day) ? o.day : today;
			if (old) {
				old.n = Math.min(3, old.n + 1);
				old.at = num(o.at) ?? old.at;
				old.day = day;
				if (text(o.from)) old.from = text(o.from);
			} else finds.push({
				k: text(o.k),
				d: o.d.map((x) => num(x) ?? 0),
				n: 1,
				s: num(o.s) ?? 1,
				a: num(o.a) ?? 0,
				...o.p ? { p: text(o.p) } : {},
				...num(o.z) !== void 0 ? { z: num(o.z) } : {},
				at: num(o.at) ?? 0,
				day,
				...text(o.from) ? { from: text(o.from) } : {}
			});
		}
		return {
			...v,
			word,
			name: w.name,
			world: w.world,
			secret: stage < 4,
			stage,
			stages: w.stages,
			next,
			grown: Math.round(grown * 10) / 10,
			quiet: v.state === "on" && !book.resting(today) && idle >= 7,
			finds,
			moons: []
		};
	}
	/**
	* Writes down what follows from the rest: points for what's ticked, levels, stages and finished comets.
	* Two devices always come to the same answer, and running it again changes nothing.
	*/
	function settle(input) {
		const book = new Book(input);
		const out = {};
		const put = (key, value) => {
			const cut = key.indexOf("/");
			const old = key.startsWith("earn/") ? book.earns.get(key.slice(5, 15))?.get(key.slice(16))?.rec : book.all(key.slice(0, cut)).get(key.slice(cut + 1));
			if (value === null ? old === void 0 : same$1(old, value)) return;
			out[key] = value;
			book.put(key, value);
		};
		const { today } = input;
		if (!book.start) put(`game/start/${today}`, true);
		const start = book.start;
		const tasks = new Map(input.tasks.map((t) => [t.id, t]));
		const goalOf = (id) => typeof book.all("link").get(id) === "string" ? book.all("link").get(id) : "";
		const pay = (day, id, title, minutes, repeats) => {
			const old = book.earns.get(day)?.get(id);
			const goal = goalOf(id);
			if (old && old.s === void 0 && !old.r && !(goal && goal !== old.g) && (old.b || !book.get("price", id)?.big)) return;
			const price = book.price({
				id,
				title,
				minutes,
				repeats
			});
			const extra = old?.f === 1 ? 1 : 0;
			const value = {
				...old?.rec ?? {},
				n: old?.n || sameAs(title)
			};
			delete value.s;
			if (!old || old.s !== void 0) Object.assign(value, {
				p: Math.max(old?.p ?? 0, price.p),
				m: minutes
			});
			else if (old.r && !price.rough) value.p = Math.max(old.p, Math.min(10, price.p + extra));
			if (price.kind && !old) value.k = price.kind;
			if (!old && day === today && num(input.now) !== void 0) value.t = input.now;
			if (price.rough && (!old || old.r)) value.r = true;
			else delete value.r;
			if (price.big && (!old || old.r || old.s !== void 0 || price.by === "claude")) value.b = true;
			if (goal && (!old?.g || daysBetween(day, today) <= 7)) value.g = goal;
			put(`earn/${day}|${id}`, value);
		};
		const since = input.from && input.from > start ? input.from : start;
		for (const [day, entries] of Object.entries(input.status)) {
			if (!isDay(day) || day < since) continue;
			for (const [id, state] of Object.entries(entries)) {
				const t = tasks.get(id);
				if (state === "done" && t) pay(day, id, t.title, t.minutes, t.repeatDays.length > 0);
			}
		}
		const items = /* @__PURE__ */ new Map();
		for (const l of input.lists) for (const i of l.items) {
			const day = i.done && i.doneAt ? localDay(i.doneAt) : "";
			items.set(i.id, day);
			if (day && day >= since) pay(day, i.id, i.title, itemMinutes(i), false);
		}
		for (const [day, list] of [...book.earns]) for (const e of day >= since ? [...list.values()] : []) {
			if (e.s !== void 0 || e.id === "challenge") continue;
			if (tasks.has(e.id) ? input.status[day]?.[e.id] !== "done" : items.has(e.id) && items.get(e.id) !== day) put(`earn/${day}|${e.id}`, null);
		}
		const goals = goalViews(book);
		for (const v of goals.values()) {
			if (v.kind !== "comet" || v.state !== "on") continue;
			if (v.count >= v.target) put(`end/${v.id}`, {
				how: "done",
				day: v.last && v.last <= today ? v.last : today
			});
			else if (v.due < today) put(`end/${v.id}`, {
				how: "flown",
				day: v.due
			});
		}
		const top = levelFor(replay(book, today).reduce((s, d) => s + d.gain, 0) + cometDays(book, today));
		for (let n = topLevel(book) + 1; n <= top; n++) put(`level/${n}`, today);
		for (const v of goals.values()) {
			if (v.kind !== "planet") continue;
			const now = stageOf(v.progress, v.worked, v.state === "done");
			for (let n = stageReached(book, v.id) + 1; n <= now; n++) put(`stage/${v.id}/${n}`, today);
		}
		return out;
	}
	function view(input) {
		const book = new Book(input);
		const { today } = input;
		const days = replay(book, today);
		const now = days[days.length - 1] ?? {
			day: today,
			points: 0,
			count: 0,
			bar: 6,
			gain: 0,
			big: false,
			mode: "normal",
			resting: false
		};
		const set = book.get("bar", today);
		const small = rec(set?.small);
		const dare = rec(set?.challenge);
		const first = book.start ?? today;
		const prices = {};
		const unpriced = [];
		for (const t of input.tasks) {
			const repeats = t.repeatDays.length > 0;
			if (repeats ? t.endDate && t.endDate < plusDays(today, -28) : (t.date ?? today) < plusDays(today, -28)) continue;
			const p = prices[t.id] = book.price({
				id: t.id,
				title: t.title,
				minutes: t.minutes,
				repeats
			});
			const open = repeats ? !t.endDate || t.endDate >= today : (t.date ?? "") >= today && input.status[t.date]?.[t.id] === void 0;
			if (p.rough && open) unpriced.push(t.id);
		}
		for (const l of input.lists) for (const i of l.items) {
			if (i.done && i.doneAt && localDay(i.doneAt) < plusDays(today, -28)) continue;
			if ((prices[i.id] = book.price({
				id: i.id,
				title: i.title,
				minutes: itemMinutes(i),
				repeats: false
			})).rough && !i.done) unpriced.push(i.id);
		}
		const paid = {};
		for (const d of days.slice(-28)) {
			const seen = /* @__PURE__ */ new Set();
			for (const e of [...book.earns.get(d.day)?.values() ?? []].sort((a, b) => b.p - a.p || (a.id < b.id ? -1 : 1))) {
				const half = !!e.n && seen.has(e.n);
				if (e.n) seen.add(e.n);
				paid[`${d.day}|${e.id}`] = {
					p: half ? Math.ceil(e.p / 2) : e.p,
					...e.f ? { felt: e.f } : {},
					...e.s !== void 0 ? { part: e.s } : {},
					...half ? { half } : {},
					...e.b ? { big: true } : {}
				};
			}
		}
		const goals = goalViews(book);
		const order = (a, b) => a.made < b.made ? -1 : a.made > b.made ? 1 : a.id < b.id ? -1 : 1;
		const planets = [...goals.values()].filter((v) => v.kind === "planet").sort(order).map((v) => planetView(book, v));
		const moons = [...goals.values()].filter((v) => v.kind === "moon").sort(order);
		for (const p of planets) p.moons = moons.filter((m) => m.of === p.id).map((m) => m.id);
		const top = topLevel(book);
		const sum = days.reduce((s, d) => s + d.gain, 0) + cometDays(book, today);
		const need = levelNeeds(top + 1);
		const have = between(0, sum - reachedAt(top), need);
		const probes = [];
		for (let n = 1; n <= top; n++) if (!book.has("probe", `L${n}`)) probes.push(`L${n}`);
		for (const v of goals.values()) {
			if (v.state !== "done") continue;
			if (v.kind === "moon" && !book.has("probe", `M${v.id}`)) probes.push(`M${v.id}`);
			if (v.kind === "planet") {
				for (const i of [
					1,
					2,
					3
				]) if (!book.has("probe", `P${v.id}-${i}`)) probes.push(`P${v.id}-${i}`);
			}
		}
		const news = [];
		for (let n = 1; n <= top; n++) if (!book.has("seen", `level/${n}`)) news.push({
			key: `level/${n}`,
			type: "level",
			n
		});
		for (const p of planets) for (let n = 2; n <= p.stage; n++) if (book.has("stage", `${p.id}/${n}`) && !book.has("seen", `stage/${p.id}/${n}`)) news.push({
			key: `stage/${p.id}/${n}`,
			type: "stage",
			n,
			goal: p.id
		});
		for (const v of goals.values()) if (v.kind !== "planet" && v.state === "done" && !book.has("seen", `end/${v.id}`)) news.push({
			key: `end/${v.id}`,
			type: "done",
			goal: v.id
		});
		const out = {
			start: first,
			days: days.slice(-28),
			level: {
				n: top,
				have: Math.round(have * 100) / 100,
				need
			},
			probes,
			planets,
			moons,
			comets: [...goals.values()].filter((v) => v.kind === "comet").sort(order),
			prices,
			paid,
			unpriced,
			news,
			today: {
				...now,
				why: text(set?.why),
				by: set && num(set.p) ? "claude" : "app",
				cut: book.has("cut", today),
				more: book.has("more", today),
				...small && text(small.say) ? { small: {
					say: text(small.say),
					...text(small.task) ? { task: text(small.task) } : {}
				} } : {},
				...dare && text(dare.say) ? { challenge: {
					say: text(dare.say),
					p: between(1, Math.round(num(dare.p) ?? 3), 5),
					...text(dare.task) ? { task: text(dare.task) } : {},
					done: !!book.earns.get(today)?.has("challenge")
				} } : {}
			}
		};
		const noted = [...book.all("note").keys()].filter((d) => isDay(d) && d <= today && d >= plusDays(today, -1)).sort().pop();
		const note = noted && book.get("note", noted);
		if (note && text(note.text)) {
			const ideas = (Array.isArray(note.ideas) ? note.ideas : []).map(rec).filter((i) => !!i && !!text(i.id) && !!text(i.say)).slice(0, 3);
			out.checkIn = {
				day: noted,
				text: text(note.text),
				kind: text(note.kind) || "usual",
				ideas: ideas.map((i) => {
					const state = book.all("idea").get(`${noted}|${text(i.id)}`);
					return {
						id: text(i.id),
						say: text(i.say),
						...state === "taken" || state === "skipped" ? { state } : {},
						...rec(i.add) ? { add: rec(i.add) } : {},
						...rec(i.change) ? { change: rec(i.change) } : {}
					};
				})
			};
		}
		const past = days[days.length - 2];
		if (!out.checkIn && past && past.day === plusDays(today, -1) && past.count && !past.resting) out.checkIn = {
			day: past.day,
			text: plainWords(past, now),
			kind: "plain",
			ideas: []
		};
		for (const [from, v] of book.all("rest")) if (isDay(from) && book.resting(today) && from <= today) {
			const to = rec(v)?.to;
			if (!isDay(to) || to >= today) out.rest = {
				from,
				...isDay(to) ? { to } : {}
			};
		}
		return out;
	}
	function plainWords(d, now) {
		return `Yesterday: ${`${d.count} ${d.count === 1 ? "thing" : "things"} done, for ${d.points} ${d.points === 1 ? "point" : "points"}.`} ${d.big ? "A big day, so take it slowly today." : d.gain >= 1 ? "That was a good day." : d.gain >= .5 ? "That was over half a good day, and it counts." : "A small day, and it counts."} Today needs ${now.bar} points.`;
	}
	/** What something would be worth, before it's a task. */
	function priceOf(game, title, minutes, repeats = false) {
		return new Book({
			today: "",
			tasks: [],
			status: {},
			lists: [],
			moods: {},
			game: Object.fromEntries(Object.entries(game).filter(([k]) => k.startsWith("type/")))
		}).price({
			id: "",
			title,
			minutes,
			repeats
		});
	}
	/** The records that one action writes. Settling comes after. */
	function act(input, a) {
		const book = new Book(input);
		const thing = (id) => {
			const t = input.tasks.find((x) => x.id === id);
			if (t) return {
				id,
				title: t.title,
				minutes: t.minutes,
				repeats: t.repeatDays.length > 0
			};
			for (const l of input.lists) for (const i of l.items) if (i.id === id) return {
				id,
				title: i.title,
				minutes: itemMinutes(i),
				repeats: false
			};
		};
		switch (a.do) {
			case "felt": {
				const e = book.earns.get(a.day)?.get(a.id);
				if (!e || e.f) return {};
				const out = { [`earn/${a.day}|${a.id}`]: {
					...e.rec,
					f: a.v,
					...a.v === 1 ? { p: Math.min(10, e.p + 1) } : {}
				} };
				const t = thing(a.id);
				if (!t) return out;
				const now = book.price(t);
				const p = between(1, now.p + a.v, 10);
				if (now.kind && now.by === "list") {
					const kind = book.index.byId.get(now.kind);
					out[`type/${now.kind}`] = {
						...book.get("type", now.kind) ?? {},
						p: between(1, kind.points + a.v, 10),
						by: "you"
					};
				} else if (t.repeats) out[`price/${a.id}`] = {
					p,
					by: "you",
					why: now.why,
					t: sameAs(t.title),
					m: t.minutes
				};
				return out;
			}
			case "part": {
				const t = thing(a.id);
				if (!t) return {};
				const old = book.earns.get(a.day)?.get(a.id);
				if (old && old.s === void 0) return {};
				const price = book.price(t);
				const s = between(.1, Math.round(a.share * 100) / 100, 1);
				const goal = book.all("link").get(a.id);
				return { [`earn/${a.day}|${a.id}`]: {
					...old?.rec ?? {},
					p: Math.max(old?.p ?? 0, 1, Math.round(price.p * s)),
					n: sameAs(t.title),
					m: t.minutes,
					s,
					...price.kind ? { k: price.kind } : {},
					...typeof goal === "string" ? { g: goal } : {},
					...a.said ? { said: a.said.slice(0, 300) } : {}
				} };
			}
			case "unpart": return book.earns.get(a.day)?.get(a.id)?.s !== void 0 ? { [`earn/${a.day}|${a.id}`]: null } : {};
			case "cut":
			case "more": return { [`${a.do}/${a.day}`]: true };
			case "challenge": {
				const dare = rec(book.get("bar", a.day)?.challenge);
				return { [`earn/${a.day}|challenge`]: a.done ? {
					p: between(1, Math.round(num(dare?.p) ?? 3), 5),
					n: "the challenge",
					m: 0
				} : null };
			}
			case "goal": return { [`goal/${a.id}`]: {
				...book.get("goal", a.id) ?? {},
				...a.goal
			} };
			case "end": return { [`end/${a.id}`]: {
				how: a.how,
				day: a.day
			} };
			case "wake": {
				const g = book.get("goal", a.id);
				return {
					[`end/${a.id}`]: null,
					...g ? { [`goal/${a.id}`]: {
						...g,
						woke: a.day
					} } : {}
				};
			}
			case "forget": {
				const out = {
					[`goal/${a.id}`]: null,
					[`end/${a.id}`]: null,
					[`far/${a.id}`]: null
				};
				for (const [id, g] of book.all("goal")) if (rec(g)?.of === a.id) out[`goal/${id}`] = null;
				for (const [task, goal] of book.all("link")) if (goal === a.id || out[`goal/${goal}`] === null) out[`link/${task}`] = null;
				return out;
			}
			case "link": return { [`link/${a.task}`]: a.goal };
			case "tally": return { [`tally/${a.goal}/${a.id}`]: a.day };
			case "untally": {
				const last = [...book.all("tally")].filter(([k]) => k.startsWith(a.goal + "/")).sort((x, y) => String(x[1]) < String(y[1]) ? -1 : 1).pop();
				return last ? { [`tally/${last[0]}`]: null } : {};
			}
			case "far": {
				const old = book.get("far", a.goal);
				return { [`far/${a.goal}`]: {
					done: between(0, Math.round(a.done), 100),
					by: a.by,
					day: a.day,
					...a.why ? { why: a.why.slice(0, 200) } : {},
					...a.by === "gemini" && old?.by === "claude" ? { was: num(old.done) } : {}
				} };
			}
			case "send": return book.has("probe", a.probe) ? {} : { [`probe/${a.probe}`]: {
				...a.find,
				g: a.goal,
				day: a.day,
				at: a.at,
				from: bestThing(book, a.day)
			} };
			case "rest": return { [`rest/${a.from}`]: a.to ? { to: a.to } : {} };
			case "back": {
				const out = {};
				for (const [from, v] of book.all("rest")) {
					const to = rec(v)?.to;
					if (isDay(to) && to < a.day) continue;
					out[`rest/${from}`] = from >= a.day ? null : { to: plusDays(a.day, -1) };
				}
				return out;
			}
			case "idea": return { [`idea/${a.day}|${a.id}`]: a.v };
			case "seen": return Object.fromEntries(a.keys.map((k) => [`seen/${k}`, true]));
			case "moved": return { [`moved/${a.id}`]: (num(book.all("moved").get(a.id)) ?? 0) + 1 };
			case "price": {
				const t = thing(a.id);
				const p = goodPoints(a.p);
				if (!t || !p) return {};
				const old = book.get("price", a.id);
				if (a.by === "gemini" && !book.price(t).rough) return {};
				return { [`price/${a.id}`]: {
					p,
					by: a.by,
					t: sameAs(t.title),
					m: t.minutes,
					...a.why ? { why: a.why.slice(0, 120) } : old && a.by === "you" && text(old.why) ? { why: text(old.why) } : {},
					...a.big ? { big: true } : {}
				} };
			}
			case "block": return { [`block/${a.day}|${a.id}`]: a.v };
		}
	}
	/** What that week was about: the biggest thing done in the last seven days. */
	function bestThing(book, day) {
		let best;
		for (let i = 0; i < 7; i++) for (const e of book.earns.get(plusDays(day, -i))?.values() ?? []) if (e.id !== "challenge" && e.s === void 0 && (!best || e.p > best.p)) best = e;
		if (!best) return "";
		const t = book.input.tasks.find((x) => x.id === best.id);
		if (t) return t.title;
		for (const l of book.input.lists) for (const i of l.items) if (i.id === best.id) return i.title;
		return "";
	}
	/** Which goal a new task probably belongs to: the one a task like it belonged to before, or one that shares its words. */
	/** Words that many goals share, so they say less about which one it is. */
	var PLAIN = new Set(words("read write finish learn make study work start pass build plan prepare complete improve practice book more good better week month year days time with from into this that"));
	function suggestGoal(input, title) {
		const book = new Book(input);
		const on = new Map([...book.all("goal")].filter(([id, g]) => rec(g) && !book.has("end", id) && rec(g).kind !== "comet").map(([id, g]) => [id, rec(g)]));
		const key = sameAs(title);
		for (const t of input.tasks) {
			const goal = book.all("link").get(t.id);
			if (typeof goal === "string" && on.has(goal) && sameAs(t.title) === key) return goal;
		}
		const mine = new Set(words(title));
		let best;
		let top = 0;
		for (const [id, g] of on) {
			const shared = words(text(g.title)).reduce((n, w) => w.length > 3 && mine.has(w) ? n + (PLAIN.has(w) ? .6 : 1) : n, 0) + (g.kind === "moon" ? .5 : 0);
			if (shared >= 1 && shared > top) {
				top = shared;
				best = id;
			}
		}
		return best;
	}
	/** A word nobody else has for a new planet, so no two are the same, and not a world that's already in the sky. */
	function freshWord(game, title, random = Math.random) {
		const taken = new Set(Object.entries(game).filter(([k, v]) => k.startsWith("goal/") && rec(v)?.kind === "planet").map(([, v]) => worldOf(text(rec(v).word) || text(rec(v).title)).world));
		let word = "";
		for (let i = 0; i < 12; i++) {
			word = `${title}#${Math.floor(random() * 0xffffff).toString(16).padStart(6, "0")}`;
			if (!taken.has(worldOf(word).world)) break;
		}
		return word;
	}
	// src/game/sheet.ts
	var DAY_NAMES = [
		"Sun",
		"Mon",
		"Tue",
		"Wed",
		"Thu",
		"Fri",
		"Sat"
	];
	var MOODS = [
		"overwhelmed",
		"drained",
		"okay",
		"good",
		"great"
	];
	var weekdayOf = (key) => (/* @__PURE__ */ new Date(`${key}T12:00:00Z`)).getUTCDay();
	var dayName = (key) => `${DAY_NAMES[weekdayOf(key)]} ${key.slice(5)}`;
	var time = (m) => `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`;
	var shortId = (id) => id.replace(/-/g, "").slice(0, 6).toUpperCase();
	var quote = (s, max = 160) => `"${s.replace(/\s+/g, " ").trim().slice(0, max)}"`;
	var some = (list, max, more) => list.length > max ? [...list.slice(0, max), `  … and ${list.length - max} more ${more}`] : list;
	function on(t, key) {
		if (t.excludedDates?.includes(key)) return false;
		if (!t.repeatDays.length) return t.date === key;
		return key >= (t.startDate ?? key) && (!t.endDate || key <= t.endDate) && t.repeatDays.includes(weekdayOf(key) + 1);
	}
	/** The bar the app would pick for a day, and how far from it the game master may go. */
	function barsFor(input, day) {
		const bar = (p) => {
			const book = new Book(input);
			book.put(`bar/${day}`, p === void 0 ? null : { p });
			return replay(book, day).pop()?.bar ?? 6;
		};
		return {
			fair: bar(),
			low: bar(1),
			high: bar(99)
		};
	}
	function nightSheet(input) {
		const { today } = input;
		const book = new Book(input);
		const v = view(input);
		const tomorrow = plusDays(today, 1);
		const out = [];
		const say = (...lines) => out.push(...lines);
		const rec = (x) => x && typeof x === "object" ? x : void 0;
		const num = (x) => typeof x === "number" && Number.isFinite(x) ? x : void 0;
		const goals = new Map([
			...v.planets,
			...v.moons,
			...v.comets
		].map((g) => [g.id, g]));
		const goalOf = (id) => goals.get(String(book.all("link").get(id) ?? ""));
		const moved = (id) => num(book.all("moved").get(id)) ?? 0;
		const forGoal = (id) => goalOf(id) ? `, for ${quote(goalOf(id).title, 60)}` : "";
		const thing = (id) => input.tasks.find((t) => t.id === id) ?? input.lists.flatMap((l) => l.items).find((i) => i.id === id);
		say(`DAY SHEET, ${dayName(today)} ${today.slice(0, 4)}${input.clock ? `, ${input.clock}` : ""}. The game started ${daysBetween(v.start, today)} days ago.`);
		if (v.rest) say(`ON A BREAK since ${v.rest.from}${v.rest.to ? ` until ${v.rest.to}` : ""}. No check-in while it lasts: save nothing tonight.`);
		const t = v.today;
		say("", "TODAY");
		say(`  ${t.points} of ${t.bar} points: ${t.big ? "a big day, counts as 1.5 good days" : t.gain >= 1 ? `a good day (${t.gain.toFixed(1)})` : `${Math.round(t.gain * 100)}% of a good day`}.${t.why ? ` You set the bar last night: ${quote(t.why)}` : " The app picked the bar."}${t.cut ? " He tapped \"Too much today\"." : ""}${t.more ? ` He asked for more${t.challenge?.done ? " and did the challenge." : "."}` : ""}`);
		const status = input.status[today] ?? {};
		const list = [...book.earns.get(today)?.values() ?? []].filter((e) => e.id !== "challenge").sort((a, b) => (a.t ?? 9999) - (b.t ?? 9999));
		const steps = (task) => {
			const all = task?.subtasks ?? [];
			if (!all.length) return "";
			const done = input.subtaskDone?.[`${today}|${task.id}`] ?? [];
			return `, ${done.length} of ${all.length} steps${done.length && done.length < all.length ? ` (left: ${all.filter((s) => !done.includes(s.id)).map((s) => s.title).join(" / ")})` : ""}`;
		};
		const line = (e) => {
			const real = num(book.all("time").get(`${today}|${e.id}`));
			return `  +${e.p} ${thing(e.id)?.title ?? e.n}, ${e.m} min${real ? ` (${real} on the timer)` : ""}${e.t !== void 0 ? `, at ${time(e.t)}` : ""}${forGoal(e.id)}${e.f === 1 ? ", felt harder than its points" : e.f === -1 ? ", felt easier than its points" : ""}${e.said ? `. He said: ${quote(e.said, 300)}` : ""}  [${shortId(e.id)}]`;
		};
		const whole = list.filter((e) => e.s === void 0);
		const parts = list.filter((e) => e.s !== void 0);
		say("  Done:", ...whole.length ? some(whole.map((e) => "  " + line(e)), 25, "done") : ["    nothing"]);
		if (parts.length) say("  Started, not finished:", ...parts.map((e) => `  ${line(e)}, about ${Math.round(e.s * 100)}% of the work${steps(input.tasks.find((x) => x.id === e.id))}`));
		const open = input.tasks.filter((x) => on(x, today) && !status[x.id] && !parts.some((e) => e.id === x.id));
		if (open.length) say("  Not done:", ...some(open.map((x) => `    ${x.title}, ${x.minutes} min${x.repeatDays.length ? ", repeats" : ""}${moved(x.id) ? `, put off ${moved(x.id)} times` : ""}${typeof book.all("block").get(`${today}|${x.id}`) === "string" ? `, in the way: ${book.all("block").get(`${today}|${x.id}`)}` : ""}${forGoal(x.id)}${steps(x)}  [${shortId(x.id)}]`), 20, "not done"));
		const ways = [...book.all("block")].map(([k, v]) => ({
			day: k.split("|")[0],
			id: k.split("|")[1],
			v
		})).filter((w) => typeof w.v === "string" && w.day < today && daysBetween(w.day, today) <= 7);
		if (ways.length) say(`  In the way lately: ${ways.sort((a, b) => a.day < b.day ? 1 : -1).slice(0, 5).map((w) => `${thing(w.id)?.title ?? "something"} (${dayName(w.day)}): ${w.v}`).join("; ")}`);
		const skipped = input.tasks.filter((x) => on(x, today) && status[x.id] === "skipped").map((x) => x.title);
		if (skipped.length) say(`  Skipped on purpose: ${skipped.join(", ")}`);
		const mood = input.moods[today];
		if (mood) say(`  Mood: ${MOODS[mood.mood] ?? mood.mood}.${mood.wentWell ? ` Went okay: ${quote(mood.wentWell, 300)}` : ""}${mood.tomorrow ? ` For tomorrow: ${quote(mood.tomorrow, 300)}` : ""}`);
		if (input.focusMinutes?.[today]) say(`  Focus timer: ${input.focusMinutes[today]} min`);
		const days = v.days.slice(-14);
		say("", "THE LAST TWO WEEKS (points of the bar)");
		say("  " + days.map((d) => `${dayName(d.day)}: ${d.resting ? "break" : `${d.points}/${d.bar}${d.big ? " big" : d.gain >= 1 ? " good" : ""}${d.mode === "push" ? " push" : ""}${input.moods[d.day] ? `, felt ${MOODS[input.moods[d.day].mood] ?? ""}` : ""}`}`).join(" | "));
		const past = v.days.filter((d) => !d.resting);
		const run = (test) => {
			let n = 0;
			for (let i = past.length - 1; i >= 0 && test(past[i]); i--) n++;
			return n;
		};
		const good = run((d) => d.gain >= 1);
		const rough = run((d) => d.gain < .5);
		say(`  Good days: ${past.filter((d) => d.count).filter((d) => d.gain >= 1).length} of ${past.length} (aim for 7 of 10). In a row now: ${good ? `${good} good` : rough ? `${rough} rough` : "none"}.`);
		const hours = new Array(24).fill(0);
		let timed = 0;
		let plan = 0;
		let real = 0;
		let known = 0;
		for (const [day, m] of book.earns) if (daysBetween(day, today) < 28) for (const e of m.values()) {
			if (e.t !== void 0 && e.m >= 15) hours[Math.floor(e.t / 60)]++, timed++;
			const took = num(book.all("time").get(`${day}|${e.id}`));
			if (took && took >= 5 && e.s === void 0 && e.m >= 10) plan += e.m, real += took, known++;
		}
		if (timed >= 12) {
			let best = 0;
			for (let h = 1; h <= 21; h++) if (hours[h] + hours[h + 1] + hours[h + 2] > hours[best] + hours[best + 1] + hours[best + 2]) best = h;
			say(`  He finishes most between ${best}:00 and ${best + 3}:00 (${hours[best] + hours[best + 1] + hours[best + 2]} of ${timed}).`);
		}
		if (known >= 4) say(`  With the timer on, tasks take ${(real / plan).toFixed(1)} times as long as planned (${known} tasks).`);
		const flags = [];
		const low = [];
		for (let i = 0; i < 6; i++) {
			const m = input.moods[plusDays(today, -i)];
			if (m && m.mood <= 1) low.push(plusDays(today, -i));
			else if (m) break;
		}
		if (input.fresh) flags.push("His devices don’t have points yet: the newest Orbit isn’t installed, or hasn’t synced. Don’t mention points, planets or the bar in the card.");
		if (low.length >= 3) flags.push(`His mood has been low for ${low.length} check-ins in a row. Use kind "care": no coaching, kind words, and suggest talking to someone he trusts or a professional.`);
		else if (low[0] === today) flags.push("His mood is low today. Keep tomorrow light.");
		if (rough >= 3) flags.push(`${rough} rough days in a row. Use kind "gentle": a low bar, and one small thing for tomorrow.`);
		if (good >= 3 && !low.length) flags.push(`${good} good days in a row. If tomorrow has room, push a little and add a challenge.`);
		if (t.big) flags.push("Today was a big day, so the app keeps tomorrow low whatever you set.");
		const bar = barsFor(input, tomorrow);
		const next = input.tasks.filter((x) => on(x, tomorrow)).sort((a, b) => (a.startMinute ?? 9999) - (b.startMinute ?? 9999));
		const price = (x) => v.prices[x.id] ?? book.price({
			id: x.id,
			title: x.title,
			minutes: x.minutes,
			repeats: x.repeatDays.length > 0
		});
		say("", `TOMORROW, ${dayName(tomorrow)}`);
		say(`  A fair bar is ${bar.fair}. The app allows ${bar.low} to ${bar.high}. What's planned adds up to ${next.reduce((n, x) => n + price(x).p, 0)} points.`);
		say(...next.length ? some(next.map((x) => `  ${x.startMinute !== void 0 ? time(x.startMinute) : x.timeOfDay ?? "anytime"} ${x.title}, ${x.minutes} min, ${price(x).big ? "big day" : `${price(x).p}${price(x).rough ? " (rough)" : ""}`}${x.repeatDays.length ? ", repeats" : ""}${moved(x.id) >= 2 ? `, put off ${moved(x.id)} times` : ""}${forGoal(x.id)}  [${shortId(x.id)}]`), 25, "planned") : ["  Nothing planned yet."]);
		const left = input.tasks.filter((x) => !x.repeatDays.length && x.date && x.date < today && x.date >= plusDays(today, -5) && !input.status[x.date]?.[x.id]);
		if (left.length) say(`  Left from earlier: ${left.slice(0, 8).map((x) => `${x.title} (${x.date.slice(5)}${moved(x.id) ? `, put off ${moved(x.id)} times` : ""}) [${shortId(x.id)}]`).join(", ")}`);
		const need = [];
		const seen = /* @__PURE__ */ new Set();
		const ask = (id, title, minutes, rough, by, where, more = "") => {
			if (seen.has(sameAs(title) + minutes)) return;
			seen.add(sameAs(title) + minutes);
			need.push(`  [${shortId(id)}] ${title}, ${minutes} min, ${where}: ${rough}${by === "gemini" ? " from Gemini" : " as a guess"}${more}`);
		};
		for (const [day, m] of book.earns) if (daysBetween(day, today) < 7) {
			for (const e of m.values()) if (e.r && thing(e.id)) ask(e.id, thing(e.id).title, e.m || 15, e.p, v.prices[e.id]?.by ?? "", `done ${day.slice(5)}`);
		}
		for (const id of v.unpriced) {
			const x = input.tasks.find((k) => k.id === id);
			const i = x ? void 0 : input.lists.flatMap((l) => l.items).find((k) => k.id === id);
			if (x) ask(id, x.title, x.minutes, v.prices[id].p, v.prices[id].by, x.repeatDays.length ? "repeats" : `planned ${x.date?.slice(5)}`, x.subtasks?.length ? `. Steps: ${x.subtasks.map((k) => k.title).join(" / ")}` : "");
			else if (i) ask(id, i.title, i.minutes ?? 15, v.prices[id].p, v.prices[id].by, "on a to-do list");
		}
		say("", need.length ? "NEEDS YOUR PRICE (only a rough one so far)" : "PRICES: everything has one.");
		say(...some(need, 40, "to price"));
		const felt = /* @__PURE__ */ new Map();
		for (const [day, m] of book.earns) if (daysBetween(day, today) < 21) {
			for (const e of m.values()) if (e.f) felt.set(e.k ?? e.n, (felt.get(e.k ?? e.n) ?? 0) + e.f);
		}
		const odd = [...felt].filter(([, n]) => Math.abs(n) >= 2).map(([k, n]) => `${book.index.byId.get(k)?.name ?? k} (${n > 0 ? "harder" : "easier"} ${Math.abs(n)} times, now ${book.index.byId.get(k)?.points ?? "?"}${book.index.byId.has(k) ? `, kind "${k}"` : ""})`);
		if (odd.length) say(`  Felt different than priced: ${odd.join("; ")}`);
		say("", "GOALS");
		const idle = (g) => {
			return daysBetween([g.last, g.made].filter(Boolean).sort().pop(), today);
		};
		const did = (id) => {
			const rows = [];
			for (let d = plusDays(today, -6); d <= today; d = plusDays(d, 1)) for (const e of book.earns.get(d)?.values() ?? []) if (e.g === id) rows.push(`${thing(e.id)?.title ?? e.n} ${num(book.all("time").get(`${d}|${e.id}`)) ?? e.m} min${e.s !== void 0 ? ` (part, ${Math.round(e.s * 100)}%)` : ""}${e.said ? `, ${quote(e.said, 200)}` : ""}`);
			return rows;
		};
		const goalLine = (g, pad) => {
			const said = g.judged;
			const amount = g.measure !== "finish" ? `${g.count} of ${g.target}${g.unit ? ` ${g.unit}` : ""}` : `${g.progress}% done${said ? ` (${said.by === "you" ? "he said so" : said.by === "gemini" ? "Gemini’s first idea" : "you"}, ${said.day.slice(5)}: ${quote(said.why || "no reason", 200)})` : v.moons.some((m) => m.of === g.id && m.share) ? " (from its steps)" : " (nobody has judged it yet)"}`;
			say(`${pad}[${shortId(g.id)}] ${g.emoji} ${g.title}: ${g.share && g.of ? `${g.share}% of it, ` : ""}${amount}${g.due ? `, wanted by ${g.due}` : ""}${g.left !== void 0 ? `, about ${g.left} h left` : ""}${g.to ? `, done ${g.from} to ${g.to}` : ""}${g.late ? ", LATE at this pace" : ""}. ${g.hours} h on ${g.worked} days${g.last ? `, last ${g.last.slice(5)}` : ""}.`);
			const week = did(g.id);
			if (week.length) say(`${pad}   this week: ${week.slice(-8).join("; ")}`);
		};
		const live = v.planets.filter((p) => p.state === "on");
		for (const p of live) {
			goalLine(p, "  ");
			say(`     its planet: stage ${p.stage} of 8, ${p.quiet ? "QUIET, nothing done for a week" : idle(p) >= 4 ? `goes quiet in ${Math.max(1, 7 - idle(p))} days` : "fine"}`);
			for (const m of v.moons.filter((x) => x.of === p.id && x.state === "on")) goalLine(m, "    ");
			const ended = v.moons.filter((x) => x.of === p.id && x.state === "done");
			if (ended.length) say(`     finished: ${ended.map((m) => `${m.title} (${m.share ?? 0}%)`).join(", ")}`);
		}
		for (const m of v.moons.filter((x) => x.state === "on" && !live.some((p) => p.id === x.of))) goalLine(m, "  ");
		for (const c of v.comets.filter((x) => x.state === "on")) say(`  [${shortId(c.id)}] ${c.emoji} ${c.title} (this week): ${c.count} of ${c.target}, until ${c.due}`);
		if (!live.length && !v.moons.some((m) => m.state === "on")) say("  None yet.");
		const judge = [...v.planets, ...v.moons].filter((g) => g.state === "on" && g.measure === "finish" && g.last === today && g.judged?.day !== today && !(g.kind === "planet" && v.moons.some((m) => m.of === g.id && m.share)));
		const sunday = weekOf(tomorrow) === tomorrow;
		if (judge.length) say(`  Worked on today, so judge how far they are: ${judge.map((g) => `[${shortId(g.id)}] ${g.title}`).join(", ")}`);
		if (sunday && live.length) say("  It’s Sunday: go over every goal, its steps and their shares.");
		const tonight = rec(book.all("note").get(today));
		if (tonight) flags.push(`You already checked in today: ${quote(String(tonight.text ?? ""), 400)} Save a new one only if he asked for it, or if he has done more since.`);
		const notes = [...book.all("note")].filter(([d]) => d < today).sort(([a], [b]) => a < b ? 1 : -1).slice(0, 3);
		if (notes.length) {
			say("", "YOUR LAST CHECK-INS (don’t repeat yourself)");
			for (const [d, n] of notes) {
				const ideas = (Array.isArray(rec(n)?.ideas) ? rec(n).ideas : []).map((i) => `${quote(String(i.say ?? ""), 90)} ${book.all("idea").get(`${d}|${i.id}`) ?? "not answered"}`);
				say(`  ${dayName(d)}: ${quote(String(rec(n)?.text ?? ""), 400)}${ideas.length ? ` Ideas: ${ideas.join("; ")}` : ""}`);
			}
		}
		const answers = [...book.all("idea").values()];
		if (answers.length >= 5) say(`  Of ${answers.length} ideas he took ${answers.filter((a) => a === "taken").length}.`);
		const you = book.all("guide").get("you");
		const gemini = book.all("guide").get("prices");
		if (typeof you === "string" && you) say("", "YOUR NOTES ABOUT HIM", you.slice(0, 2500));
		say("", typeof gemini === "string" && gemini ? `THE GUIDE GEMINI PRICES WITH\n${gemini.slice(0, 1200)}` : "GEMINI HAS NO PRICE GUIDE YET.");
		if (flags.length) out.splice(1, 0, "KEEP IN MIND", ...flags.map((f) => `  ! ${f}`), "");
		return out.join("\n");
	}
	// src/game/index.ts
	var kept = {};
	var apply = (game, changes) => {
		for (const [k, v] of Object.entries(changes)) if (v === null) delete game[k];
		else game[k] = v;
	};
	/** Hands over the game's records. They stay here until they're loaded again, so they don't travel with every call. */
	function load(game) {
		kept = JSON.parse(game);
	}
	/** Does something (or nothing), settles the records, and says what changed and how everything looks now. */
	function run(input, action = "") {
		const data = JSON.parse(input);
		data.game = data.game ?? kept;
		const changes = {};
		const steps = action ? [].concat(JSON.parse(action)) : [];
		for (const step of steps) {
			const c = act(data, step);
			Object.assign(changes, c);
			apply(data.game, c);
		}
		const c = settle(data);
		Object.assign(changes, c);
		apply(data.game, c);
		return JSON.stringify({
			changes,
			view: view(data)
		});
	}
	/** What a title is worth before it's a task, for the add page. */
	function price(title, minutes, repeats = false, game = "") {
		return JSON.stringify(priceOf(game ? JSON.parse(game) : kept, title, minutes, repeats));
	}
	function suggest(input, title) {
		const data = JSON.parse(input);
		data.game = data.game ?? kept;
		return suggestGoal(data, title) ?? "";
	}
	/** The records as the app would have them now, for a repository whose devices haven't caught up yet. */
	function upToDate(input) {
		const data = JSON.parse(input);
		data.game = { ...data.game ?? kept };
		apply(data.game, settle(data));
		return data;
	}
	/** Everything the game master needs to know about today, as text. */
	function sheet(input) {
		const game = JSON.parse(input).game ?? kept;
		return nightSheet({
			...upToDate(input),
			fresh: !Object.keys(game).some((k) => k.startsWith("game/start/"))
		});
	}
	/** The whole price list, his own prices included: id -> name, points, minutes, why. */
	function kinds(input) {
		const game = JSON.parse(input).game ?? kept;
		return JSON.stringify(Object.fromEntries(new Book({
			today: "",
			tasks: [],
			status: {},
			lists: [],
			moods: {},
			game
		}).index.kinds.map((k) => [k.id, {
			name: k.name,
			points: k.points,
			minutes: k.minutes,
			why: k.why
		}])));
	}
	/** The words a price belongs to: the same for "Study physics" and "studying Physics!". */
	var same = (title) => sameAs(title);
	/** The bar the app would pick for a day, and the lowest and highest one it allows. */
	var bars = (input, day) => JSON.stringify(barsFor(upToDate(input), day));
	/** A word for a new planet, so it's unlike any other. */
	var word = (title, game = "") => freshWord(game ? JSON.parse(game) : kept, title);
	var finds = JSON.stringify(FINDS);
	exports.act = act;
	exports.bars = bars;
	exports.finds = finds;
	exports.kinds = kinds;
	exports.load = load;
	exports.price = price;
	exports.run = run;
	exports.same = same;
	exports.settle = settle;
	exports.sheet = sheet;
	exports.suggest = suggest;
	exports.view = view;
	exports.word = word;
	return exports;
})({});

if (typeof module !== 'undefined') module.exports = OrbitGame;
