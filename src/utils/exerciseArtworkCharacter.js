import verifiedArtwork from './exerciseArtworkCharacters.json';

export function exerciseArtworkCharacter({ uri, availability }, characters = verifiedArtwork) {
  if (!uri || availability === 'unavailable') return 'female';
  if (availability !== 'ready') return null;
  const character = characters[uri];
  return character === 'male' || character === 'female' ? character : null;
}
