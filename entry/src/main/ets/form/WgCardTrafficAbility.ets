/**
 * The traffic card's provider.
 *
 * The launcher treats a form entry as a card of its own, so "the 1x2 with the
 * counters" is a second entry in the picker rather than a setting inside the
 * existing card: the plain 1x2 stays exactly what it was, and placing one does
 * not touch the other. Everything else -- the size hand-off, the registry, the
 * refresh, the two taps -- is the base class; only the face differs.
 */
import WgCardAbility from './WgCardAbility';

export default class WgCardTrafficAbility extends WgCardAbility {
  protected variant(): string {
    return 'traffic';
  }
}
