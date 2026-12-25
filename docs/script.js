// The hero illustration. Every pair is a real suggestion from the app's own tests.
const samples = [
  ['I look forward to hea', 'ring from you soon.'],
  ['Please let me know if you have any ques', 'tions.'],
  ['I wanted to let you know that I will be able to atte', 'nd the meeting on Tuesday.'],
  ['The meeting has been moved to Thursday, so we should', ' plan accordingly.'],
];
const typed = document.querySelector('#typed');
const ghost = document.querySelector('#ghost');
let index = 0;
let next;

function accept(all) {
  const rest = ghost.textContent;
  if (!rest) return show(index + 1);
  const part = all ? rest : rest.match(/^\s*\S+/)[0];
  typed.textContent += part;
  ghost.textContent = rest.slice(part.length);
  clearTimeout(next);
  if (!ghost.textContent) next = setTimeout(() => show(index + 1), 1800);
}

function show(i) {
  clearTimeout(next);
  index = i % samples.length;
  typed.textContent = samples[index][0];
  ghost.textContent = samples[index][1];
}

document.querySelector('#key-tab').addEventListener('click', () => accept(false));
document.querySelector('#key-all').addEventListener('click', () => accept(true));
document.querySelector('#key-esc').addEventListener('click', () => {
  clearTimeout(next);
  ghost.textContent = '';
  next = setTimeout(() => show(index + 1), 1800);
});
