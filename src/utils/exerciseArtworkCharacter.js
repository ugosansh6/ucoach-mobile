import verifiedArtwork from './exerciseArtworkCharacters.json';

export function exerciseArtworkCharacter({ uri, character, availability }, characters = verifiedArtwork) {
  if (!uri || availability === 'unavailable') return 'female';
  if (availability !== 'ready') return null;
  const verified = character ?? characters[uri];
  return verified === 'male' || verified === 'female' ? verified : null;
}
