import Foundation

/// JavaScript bridge injected into both the outer `antigravity.google.com` shell
/// and the cross-origin `antigravity.static.usercontent.goog` Remote Control iframe
/// via `WKUserScript(..., forMainFrameOnly: false)`.
enum RemoteBridgeScript {
    static let messageHandlerName = "agyNativeBridge"

    static let source: String = #"""
    (function() {
      if (window.__agyNativeBridgeInstalled) return;
      window.__agyNativeBridgeInstalled = true;

      const isOuterShell = location.hostname === 'antigravity.google.com';
      const isAppFrame = location.hostname.endsWith('googleusercontent.com') ||
                         location.hostname.endsWith('usercontent.goog') ||
                         !!document.querySelector('[data-testid="mobile-layout"]');

      function postToNative(payload) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.agyNativeBridge) {
            window.webkit.messageHandlers.agyNativeBridge.postMessage(payload);
          }
        } catch (_) {}
      }

      // 1. Outer shell auth-state detector
      if (isOuterShell) {
        let lastAuth = null;
        function checkAuth() {
          const text = (document.body && document.body.innerText) ? document.body.innerText : '';
          const hasIframe = !!document.querySelector('iframe[title*="Antigravity"], iframe[src*="usercontent.goog"]');
          const looksSignedOut = !hasIframe && (
            text.includes('Welcome to Antigravity') ||
            !!document.querySelector('button[aria-label*="Sign in"], a[href*="accounts.google.com"]')
          );
          const state = hasIframe ? 'connected' : (looksSignedOut ? 'signedOut' : 'loading');
          if (state !== lastAuth) {
            lastAuth = state;
            postToNative({ type: 'authState', state: state, url: location.href });
          }
        }
        const authObs = new MutationObserver(checkAuth);
        if (document.documentElement) {
          authObs.observe(document.documentElement, { childList: true, subtree: true });
        }
        setInterval(checkAuth, 1200);
        checkAuth();
        return;
      }

      // 2. Inner Remote Control iframe DOM extractor & action dispatcher
      let debounceTimer = null;
      let lastSnapshotJSON = '';

      function cleanText(el) {
        if (!el) return '';
        return (el.innerText || el.textContent || '').replace(/\u00A0/g, ' ').trim();
      }

      function parseConversationRow(row, projectId) {
        const link = row.querySelector('a.agy-button, a[href*="/c/"]') || row.querySelector('a');
        const href = link ? (link.getAttribute('href') || '') : '';
        const idMatch = href.match(/\/c\/([^/?#]+)/);
        const id = idMatch ? idMatch[1] : (href || cleanText(row).slice(0, 48));
        const hasAttention = !!row.querySelector('[data-testid="attention-dot"]');

        // Extract title & relative time cleanly from link children
        let title = '';
        let relativeTime = '';
        if (link) {
          const spans = Array.from(link.querySelectorAll('span, div')).filter(n => n.children.length === 0 && cleanText(n).length > 0);
          if (spans.length > 0) {
            title = cleanText(spans[0]);
            if (spans.length > 1) {
              const maybeTime = cleanText(spans[spans.length - 1]);
              if (/^(\d+[smhdw]|now|just now)$/i.test(maybeTime)) {
                relativeTime = maybeTime;
              }
            }
          }
          if (!title) title = cleanText(link);
        } else {
          title = cleanText(row);
        }

        return {
          id: id || ('conv-' + Math.random().toString(36).slice(2, 8)),
          title: title || 'Untitled Conversation',
          href: href,
          projectId: projectId || '',
          relativeTime: relativeTime,
          hasAttention: hasAttention
        };
      }

      function extractProjectsAndConversations() {
        const projects = [];
        const ungrouped = [];
        const sidebar = document.querySelector('[data-testid="conversation-list-sidebar"]');
        if (!sidebar) return { projects, ungrouped };

        const headers = Array.from(sidebar.querySelectorAll('[data-testid="project-header-container"]'));
        const seenRows = new Set();

        headers.forEach((hdr, idx) => {
          const nameEl = hdr.querySelector('[data-testid="project-header-name"]');
          const btn = hdr.querySelector('[data-testid="project-header"]');
          const newLink = hdr.querySelector('a[aria-label="New Conversation in Project"]');
          const name = cleanText(nameEl) || ('Project ' + (idx + 1));
          const isExpanded = btn ? (btn.getAttribute('aria-expanded') !== 'false') : true;
          const newHref = newLink ? newLink.getAttribute('href') : null;
          let projectId = name;
          if (newHref) {
            const m = newHref.match(/[?&]project=([^&]+)/);
            if (m) projectId = decodeURIComponent(m[1]);
          }

          // Collect sibling conversation rows belonging to this project group
          const groupRoot = hdr.parentElement;
          const rows = groupRoot ? Array.from(groupRoot.querySelectorAll('[data-testid="conversation-row-sidebar"]')) : [];
          const convs = [];
          rows.forEach(r => {
            seenRows.add(r);
            convs.push(parseConversationRow(r, projectId));
          });

          projects.push({
            id: projectId,
            name: name,
            isExpanded: isExpanded,
            newChatHref: newHref,
            conversations: convs
          });
        });

        const allRows = Array.from(sidebar.querySelectorAll('[data-testid="conversation-row-sidebar"]'));
        allRows.forEach(r => {
          if (!seenRows.has(r)) {
            ungrouped.push(parseConversationRow(r, ''));
          }
        });

        return { projects, ungrouped };
      }

      function extractMessages() {
        const messages = [];
        const headings = Array.from(document.querySelectorAll('h5, h6')).filter(h => {
          const t = cleanText(h).toLowerCase();
          return t === 'you said' || t === 'agent said';
        });

        headings.forEach((heading, idx) => {
          const isUser = heading.tagName.toLowerCase() === 'h5';
          const container = heading.parentElement;
          if (!container) return;

          // Extract code blocks separately
          const codeBlocks = [];
          const preNodes = Array.from(container.querySelectorAll('pre'));
          preNodes.forEach((pre, cIdx) => {
            const codeEl = pre.querySelector('code') || pre;
            const codeText = (codeEl.innerText || codeEl.textContent || '').trim();
            if (codeText) {
              const langMatch = (codeEl.className || '').match(/language-([a-z0-9_+-]+)/i);
              codeBlocks.push({
                id: 'code-' + idx + '-' + cIdx,
                language: langMatch ? langMatch[1] : 'code',
                code: codeText
              });
            }
          });

          // Thinking / worked accordion summary
          let thinkingSummary = null;
          const accordionBtn = Array.from(container.querySelectorAll('button[aria-expanded]')).find(b => {
            const t = cleanText(b);
            return /worked|thought|thinking|step/i.test(t);
          });
          if (accordionBtn) {
            thinkingSummary = cleanText(accordionBtn);
          }

          // Review / diff card
          const reviewBtn = Array.from(container.querySelectorAll('button')).find(b => cleanText(b) === 'Review');
          const hasReviewCard = !!reviewBtn;
          const reviewSummary = reviewBtn && reviewBtn.parentElement ? cleanText(reviewBtn.parentElement).replace(/Review$/, '').trim() : null;

          // Relative timestamp
          let relativeTime = '';
          const timeNode = Array.from(container.querySelectorAll('span, time')).reverse().find(n => {
            const t = cleanText(n);
            return /^(\d+[smhdw]\s*ago|\d+[smhdw]|just now|now)$/i.test(t);
          });
          if (timeNode) relativeTime = cleanText(timeNode);

          // Main prose text (excluding code blocks, headings, and toolbar button labels)
          const clone = container.cloneNode(true);
          clone.querySelectorAll('h5, h6, pre, button').forEach(n => n.remove());
          const bodyText = cleanText(clone);

          if (bodyText || codeBlocks.length > 0 || thinkingSummary || hasReviewCard) {
            messages.push({
              id: (isUser ? 'u-' : 'a-') + idx + '-' + bodyText.slice(0, 24),
              role: isUser ? 'user' : 'assistant',
              text: bodyText,
              codeBlocks: codeBlocks,
              thinkingSummary: thinkingSummary,
              relativeTime: relativeTime,
              hasReviewCard: hasReviewCard,
              reviewSummary: reviewSummary
            });
          }
        });

        return messages;
      }

      function extractLiveActions() {
        const actions = [];
        const keywords = ['allow', 'approve', 'accept', 'deny', 'reject', 'cancel', 'retry', 'stop', 'continue', 'run'];
        const buttons = Array.from(document.querySelectorAll('button:not([disabled])'));
        buttons.forEach((btn, idx) => {
          if (btn.closest('[data-testid="mobile-title-bar"]') ||
              btn.closest('[data-testid="agent-input-box"]') ||
              btn.closest('[data-testid="conversation-list-sidebar"]')) {
            return;
          }
          const label = cleanText(btn);
          if (!label || label.length > 36) return;
          const lower = label.toLowerCase();
          if (keywords.some(k => lower === k || lower.startsWith(k + ' '))) {
            btn.setAttribute('data-agy-native-action', String(idx));
            actions.push({
              id: String(idx),
              title: label,
              isPrimary: lower.startsWith('allow') || lower.startsWith('approve') || lower.startsWith('accept') || lower.startsWith('run') || lower.startsWith('continue'),
              isDestructive: lower.startsWith('deny') || lower.startsWith('reject') || lower.startsWith('stop')
            });
          }
        });
        return actions;
      }

      function collectSnapshot() {
        const instanceBtn = document.querySelector('[data-testid="instance-selector-trigger"]');
        const instanceName = cleanText(instanceBtn) || 'Antigravity';
        const isInstanceOnline = !!instanceBtn;

        const backBtn = document.querySelector('button[aria-label="Back to home"]');
        const breadcrumb = document.querySelector('nav[aria-label="Breadcrumb"]');
        const isInChatView = !!backBtn || location.pathname.includes('/c/');
        const chatTitle = cleanText(breadcrumb) || '';

        const modelLabelEl = document.querySelector('[data-testid="model-selector-trigger-label"]') ||
                             document.querySelector('[data-testid="model-selector-trigger"]');
        const selectedModel = cleanText(modelLabelEl);

        const sendBtn = document.querySelector('[data-testid="send-button"]');
        const canSend = !!sendBtn && !sendBtn.disabled;
        const stopBtn = document.querySelector('button[aria-label*="Stop"], [data-testid*="stop"]');
        const isGenerating = !!stopBtn;

        const { projects, ungrouped } = extractProjectsAndConversations();
        const messages = isInChatView ? extractMessages() : [];
        const liveActions = isInChatView ? extractLiveActions() : [];

        return {
          route: location.pathname + location.search,
          isInChatView: isInChatView,
          instanceName: instanceName,
          isInstanceOnline: isInstanceOnline,
          chatTitle: chatTitle,
          selectedModel: selectedModel,
          isGenerating: isGenerating,
          canSend: canSend,
          projects: projects,
          ungroupedConversations: ungrouped,
          messages: messages,
          liveActions: liveActions
        };
      }

      function emitSnapshot(force) {
        const snap = collectSnapshot();
        const json = JSON.stringify(snap);
        if (force || json !== lastSnapshotJSON) {
          lastSnapshotJSON = json;
          postToNative({ type: 'snapshot', snapshot: snap });
        }
      }

      function scheduleEmit() {
        if (debounceTimer) clearTimeout(debounceTimer);
        debounceTimer = setTimeout(() => emitSnapshot(false), 120);
      }

      // Expose callable actions for Swift
      window.__agyBridge = {
        forceSync: function() {
          emitSnapshot(true);
        },
        openConversation: function(href) {
          const link = Array.from(document.querySelectorAll('a')).find(a => a.getAttribute('href') === href);
          if (link) {
            link.click();
            setTimeout(() => emitSnapshot(true), 250);
            return true;
          }
          if (href) {
            location.href = href;
            return true;
          }
          return false;
        },
        goHome: function() {
          const backBtn = document.querySelector('button[aria-label="Back to home"]');
          if (backBtn) {
            backBtn.click();
            setTimeout(() => emitSnapshot(true), 200);
            return true;
          }
          return false;
        },
        newConversation: function(newChatHref) {
          if (newChatHref) {
            const link = Array.from(document.querySelectorAll('a')).find(a => a.getAttribute('href') === newChatHref);
            if (link) {
              link.click();
              setTimeout(() => emitSnapshot(true), 250);
              return true;
            }
          }
          const anyNew = document.querySelector('a[aria-label="New Conversation in Project"]');
          if (anyNew) {
            anyNew.click();
            setTimeout(() => emitSnapshot(true), 250);
            return true;
          }
          return false;
        },
        sendMessage: function(text) {
          const input = document.querySelector('[role="combobox"][aria-label="Message input"][contenteditable="true"]') ||
                        document.querySelector('[data-testid="agent-input-box"] [contenteditable="true"]');
          if (!input) return false;
          input.focus();
          // Select existing content and insert text via execCommand so Lexical/React state updates natively
          try {
            const sel = window.getSelection();
            const range = document.createRange();
            range.selectNodeContents(input);
            sel.removeAllRanges();
            sel.addRange(range);
            document.execCommand('insertText', false, text);
          } catch (_) {
            input.textContent = text;
            input.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: text }));
          }
          setTimeout(() => {
            const sendBtn = document.querySelector('[data-testid="send-button"]');
            if (sendBtn && !sendBtn.disabled) {
              sendBtn.click();
            } else {
              input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true }));
            }
            setTimeout(() => emitSnapshot(true), 300);
          }, 80);
          return true;
        },
        triggerLiveAction: function(actionId) {
          const btn = document.querySelector('[data-agy-native-action="' + actionId + '"]');
          if (btn) {
            btn.click();
            setTimeout(() => emitSnapshot(true), 250);
            return true;
          }
          return false;
        },
        reloadApp: function() {
          const btn = document.querySelector('[data-testid="mobile-reload-app"]');
          if (btn) {
            btn.click();
          } else {
            location.reload();
          }
          setTimeout(() => emitSnapshot(true), 500);
          return true;
        }
      };

      const observer = new MutationObserver(scheduleEmit);
      if (document.documentElement) {
        observer.observe(document.documentElement, { childList: true, subtree: true, characterData: true, attributes: true });
      }
      setInterval(() => emitSnapshot(false), 2500);
      setTimeout(() => emitSnapshot(true), 400);
    })();
    """#
}
