// The editor speaks English by itself and needs no dictionary for it. But where it
// finds exactly one dictionary, it takes that language for every editor, whatever
// language a page asks for. This empty English dictionary keeps the choice with the
// page: an editor is German only where it is asked to be (see html_editor.js).
( function( dictionaries ) {
  dictionaries.en = dictionaries.en || { dictionary: {}, getPluralForm: null };
} )( window.CKEDITOR_TRANSLATIONS = window.CKEDITOR_TRANSLATIONS || {} );
