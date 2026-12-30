// Run from the repository root. See docs/CAMPUS_ART.md.
const fs = require('node:fs');
const path = require('node:path');
const {Resvg} = require('@resvg/resvg-js');
const out = process.argv[2] || '.tmp/campus-art';
const defs = fs.readFileSync(path.join(__dirname, 'motifs.svg'), 'utf8').match(/<defs>[\s\S]*<\/defs>/)[0];
const ink = '#152653', cream = '#fffbed', sun = '#fff29f';
const use = (id, x, y, w, h = w) =>
  `<use href="#pm-${id}" x="${x}" y="${y}" width="${w}" height="${h}"/>`;
const dot = (x,y,r,fill) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}"/>`;
const spark = (x,y,k=1,fill=sun) =>
  `<path transform="translate(${x} ${y}) scale(${k})" d="M0-10Q1-1 9 0Q1 1 0 10Q-1 1-9 0Q-1-1 0-10Z" fill="${fill}" stroke="${ink}" stroke-width="1.45" stroke-linejoin="round"/>`;
const rays = (x,y,angle,c=ink) =>
  `<path d="M0 0l-7-8M-5 5l-10-3M6-4l-1-8" transform="translate(${x} ${y}) rotate(${angle})" stroke="${c}" stroke-width="2.6" stroke-linecap="round"/>`;
const swoop = (fill,angle=0) =>
  `<g transform="rotate(${angle} 96 54)"><path d="M-50 150Q-9 58 79 65T250-38V210H-50Z" fill="${fill}"/><path d="M-50 149Q-9 58 79 65T250-38" fill="none" stroke="${cream}" stroke-width="2"/></g>`;
const screen = (x,y,r) => `<g opacity=".32">${dot(x,y,r,'url(#pm-micro)')}</g>`;
const orbit = (a,c=cream) =>
  `<ellipse cx="96" cy="54" rx="90" ry="24" transform="rotate(${a} 96 54)" fill="none" stroke="${c}" stroke-width="1.6"/>`;
const music = (x,y,angle) =>
  `<g transform="translate(${x} ${y}) rotate(${angle})" fill="${ink}"><ellipse rx="4.7" ry="3.5"/><path d="M2 0v-17l10 3v5l-7-2V0Z"/></g>`;
const hillside = (color) => `<path d="M0 64C90 36 109 88 192 44V108H0Z" fill="${color}"/>`;
const scenes = {
  // Posters. The central 108 × 108 doubles as the square feed thumbnail.
  analyst: ['#b2e8e4', screen(166,99,51), orbit(-18), spark(39,70), spark(156,28,.65), use('data',48,6,96)],
  career: ['#ffdaaf', dot(98,60,48,cream), screen(31,92,42), rays(48,34,8), spark(147,19,.78),use('case',49,6,94)],
  developer: ['#baceff', swoop('#a7e8e5',-11), screen(8,99,50), spark(45,34,.88),rays(147,65,136),use('phone',46,4,100)],
  designer: ['#dfd2ff', screen(186,11,45), orbit(15), spark(147,74), spark(42,23,.68,cream), use('design',48,6,96)],
  guidelines: ['#ffe597', swoop('#ffb491',-5), spark(43,75), rays(139,24,76), use('check',49,6,94)],
  night: ['#314db5',dot(98,53,46,'#86cded'),screen(94,57,45),rays(48,29,6,cream),spark(157,65),spark(30,86,.68),use('hoop',45,4,100)],
  mobile: ['#c5efd9',screen(9,113,51),dot(98,54,46,cream),rays(47,32,12), spark(157,60,.85),use('pc',52,8,90)],
  courtyard: ['#fcbcae', screen(164,4,42),dot(97,54,48,'#ffe7b0'),music(37,50,-21),music(155,76,15),use('vinyl',48,5,96)],
  junior: ['#b6dffb',swoop('#779fea',-12), screen(166,106,38),spark(151,21),use('data',44,5,94),use('talk',106,56,45)],
  // Secondary frames.
  workstation: ['#c6efdc',screen(19,81,61),orbit(-20),use('pc',43,6,92),use('data',116,31,61),spark(39,28,.7)],
  teamwork: ['#bccafa',dot(92,45,57,cream),use('talk',45,10,94),use('love',118,44,55),rays(41,47,-25)],
  campus: ['#b5e3f1',use('campus',0,-2,111),use('pass',90,16,85),spark(166,28)],
  interview: ['#ffd6ae',swoop('#ffac96'),use('case',34,16,83),use('talk',96,1,69),spark(151,79)],
  access: ['#d4c6ff',screen(149,48,62),use('pass',34,8,93),use('check',94,17,75),spark(34,28,.7)],
  coding: ['#8ad6e1',orbit(16),use('pc',29,8,92),use('phone',99,12,85),spark(33,16,.68)],
  launch: ['#9893ee',orbit(-21),use('orbit',30,3,102),use('phone',115,19,70),spark(23,47)],
  // Survey background. Keep the text area on the left quiet.
  'poll-feed': ['#355ca8',dot(163,52,61,'#5fc1cf'),screen(167,45,57),use('feed',106,4,91),rays(111,25,18,cream),spark(179,64,.62)],
  // Spotlight. Keep the lower left quiet for Flutter's title and subtitle.
  'banner-career': ['#334fbb', dot(154,44,55,'#7fd9df'),screen(154,44,55),use('pass',136,3,53),use('case',93,3,63),rays(88,31,18,cream),spark(45,34,.68),hillside('#263e98')],
  'banner-survey': ['#126579',dot(156,61,64,'#64c8c9'),screen(149,47,51),use('talk',92,2,69),use('love',141,20,45),spark(65,33,.8),rays(167,15,75,cream),hillside('#105568')],
  'banner-site': ['#304fbe','<clipPath id="sky"><circle cx="160" cy="79" r="78"/></clipPath>', '<g clip-path="url(#sky)">',use('campus',80,-1,122),'</g>',use('orbit',40,5,55),hillside('#203d86')],
};
fs.mkdirSync(out,{recursive:true});
const svg = (width,height,body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${defs}${body}</svg>`;
function save(name,src,scale) {
  const png = new Resvg(src,{fitTo:{mode:'zoom',value:scale}}).render().asPng();
  if(png.length >= 2097152) throw Error(name+' exceeds PocketBase limit');
  fs.writeFileSync(path.join(out,name+'.png'),png);
}
const preview = [];
for(const [name,[bg,...layers]] of Object.entries(scenes)) {
  const body = `<rect width="192" height="108" fill="${bg}"/>`+layers.join('');
  save(name,svg(192,108,body),7);
  const i = preview.length;
  preview.push(`<svg x="${i%4*195}" y="${Math.floor(i/4)*111}" width="192" height="108" viewBox="0 0 192 108">${body}</svg>`);
}
const height = Math.ceil(preview.length / 4) * 111;
save('overview',svg(780,height,`<rect width="780" height="${height}" fill="#f3f5fc"/>`+preview.join('')),1.5);
