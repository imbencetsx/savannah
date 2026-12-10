/// Editable controls the drafts relay needs to protect, in the document’s isolated world.
enum PageDraftFields {
    static let script = """
    const actions = new Set(['button', 'submit', 'reset', 'image', 'hidden']);
    const editableStart = new WeakMap();
    document.addEventListener('beforeinput', event => {
      const el = event.target;
      if (event.isTrusted && el?.isContentEditable && !fields.has(el)) editableStart.set(el, el.innerHTML);
    }, true);
    function eligible(el) {
      return el.isContentEditable || el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement ||
        (el instanceof HTMLInputElement && !actions.has(el.type));
    }
    function edited(el) {
      if (el.isContentEditable) return !editableStart.has(el) || el.innerHTML !== editableStart.get(el);
      if (el instanceof HTMLSelectElement) {
        const options = Array.from(el.options);
        if (el.multiple) return options.some(option => option.selected !== option.defaultSelected);
        const chosen = options.filter(option => option.defaultSelected).pop();
        const first = el.size <= 1 ? options.find(option => !option.disabled && !option.parentElement.disabled) : null;
        return el.selectedIndex !== (chosen?.index ?? first?.index ?? -1);
      }
      if (el instanceof HTMLInputElement) {
        if (el.type === 'checkbox' || el.type === 'radio') return el.checked !== el.defaultChecked;
        if (el.validity.badInput) return true;
        if (el.type === 'file') return el.files.length > 0;
        // A fresh control gives the authored default the same sanitisation as the live value.
        const initial = document.createElement('input');
        initial.type = el.type;
        for (const name of ['min', 'max', 'step', 'multiple']) {
          const value = el.getAttribute(name);
          if (value !== null) initial.setAttribute(name, value);
        }
        initial.value = el.defaultValue;
        return el.value !== initial.value;
      }
      return el.value !== el.defaultValue;
    }
    """
}
