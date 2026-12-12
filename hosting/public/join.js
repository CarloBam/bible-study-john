(function () {
  var STORAGE_KEY = 'bible_study_join_steps_done';
  var TOTAL_STEPS = 4;

  function loadDoneSteps() {
    try {
      var raw = window.localStorage.getItem(STORAGE_KEY);
      if (!raw) return {};
      var parsed = JSON.parse(raw);
      return parsed && typeof parsed === 'object' ? parsed : {};
    } catch (_) {
      return {};
    }
  }

  function saveDoneSteps(doneMap) {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(doneMap));
    } catch (_) {
      // Ignore storage errors (private browsing or restricted storage).
    }
  }

  function clearDoneSteps() {
    try {
      window.localStorage.removeItem(STORAGE_KEY);
    } catch (_) {
      // Ignore storage errors.
    }
  }

  function renderSteps(doneMap) {
    var cards = document.querySelectorAll('.step-card[data-step]');
    var nextStep = null;
    var doneCount = 0;

    for (var i = 1; i <= TOTAL_STEPS; i++) {
      if (doneMap[String(i)]) {
        doneCount++;
      } else if (nextStep === null) {
        nextStep = i;
      }
    }

    cards.forEach(function (card) {
      var step = card.getAttribute('data-step');
      var isDone = Boolean(doneMap[step]);
      var isNext = nextStep !== null && String(nextStep) === step;
      card.classList.toggle('is-done', isDone);
      card.classList.toggle('is-next', isNext);
    });

    var summaryEl = document.getElementById('step-progress-summary');
    if (summaryEl) {
      if (doneCount === 0) {
        summaryEl.textContent = '4 quick steps below';
      } else if (doneCount >= TOTAL_STEPS) {
        summaryEl.textContent = 'All 4 steps ticked';
      } else {
        summaryEl.textContent = doneCount + ' of ' + TOTAL_STEPS + ' steps done';
      }
    }
  }

  var doneSteps = loadDoneSteps();
  renderSteps(doneSteps);

  var actionButtons = document.querySelectorAll('[data-step-action]');
  actionButtons.forEach(function (el) {
    el.addEventListener('click', function () {
      var step = el.getAttribute('data-step-action');
      if (!step) return;
      doneSteps[step] = true;
      saveDoneSteps(doneSteps);
      renderSteps(doneSteps);
    });
  });

  var resetBtn = document.getElementById('reset-steps-btn');
  var copyBtn = document.getElementById('copy-code-btn');
  var codeEl = document.getElementById('group-code');
  if (resetBtn) {
    resetBtn.addEventListener('click', function () {
      doneSteps = {};
      clearDoneSteps();
      renderSteps(doneSteps);
      if (copyBtn) {
        copyBtn.textContent = 'Copy code';
      }
    });
  }

  if (copyBtn && codeEl) {
    copyBtn.addEventListener('click', function () {
      var code = codeEl.textContent.trim();
      if (!navigator.clipboard || !navigator.clipboard.writeText) return;
      navigator.clipboard.writeText(code).then(function () {
        copyBtn.textContent = 'Copied';
      }).catch(function () {});
    });
  }
})();
