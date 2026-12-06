var __defProp = Object.defineProperty;
var __getOwnPropNames = Object.getOwnPropertyNames;
var __esm = (fn, res) => function __init() {
  return fn && (res = (0, fn[__getOwnPropNames(fn)[0]])(fn = 0)), res;
};
var __export = (target, all) => {
  for (var name in all)
    __defProp(target, name, { get: all[name], enumerable: true });
};

// node_modules/tslib/tslib.es6.mjs
function __rest(s, e) {
  var t = {};
  for (var p in s) if (Object.prototype.hasOwnProperty.call(s, p) && e.indexOf(p) < 0)
    t[p] = s[p];
  if (s != null && typeof Object.getOwnPropertySymbols === "function")
    for (var i = 0, p = Object.getOwnPropertySymbols(s); i < p.length; i++) {
      if (e.indexOf(p[i]) < 0 && Object.prototype.propertyIsEnumerable.call(s, p[i]))
        t[p[i]] = s[p[i]];
    }
  return t;
}
var init_tslib_es6 = __esm({
  "node_modules/tslib/tslib.es6.mjs"() {
  }
});

// node_modules/@capacitor/core/dist/index.js
var ExceptionCode, CapacitorException, getPlatformId, createCapacitor, initCapacitorGlobal, Capacitor, registerPlugin, WebPlugin, encode, decode, CapacitorCookiesPluginWeb, CapacitorCookies, readBlobAsBase64, normalizeHttpHeaders, buildUrlParams, buildRequestInit, CapacitorHttpPluginWeb, CapacitorHttp, SystemBarsStyle, SystemBarType, SystemBarsPluginWeb, SystemBars;
var init_dist = __esm({
  "node_modules/@capacitor/core/dist/index.js"() {
    (function(ExceptionCode2) {
      ExceptionCode2["Unimplemented"] = "UNIMPLEMENTED";
      ExceptionCode2["Unavailable"] = "UNAVAILABLE";
    })(ExceptionCode || (ExceptionCode = {}));
    CapacitorException = class extends Error {
      constructor(message, code, data) {
        super(message);
        this.message = message;
        this.code = code;
        this.data = data;
      }
    };
    getPlatformId = (win) => {
      var _a, _b;
      if (win === null || win === void 0 ? void 0 : win.androidBridge) {
        return "android";
      } else if ((_b = (_a = win === null || win === void 0 ? void 0 : win.webkit) === null || _a === void 0 ? void 0 : _a.messageHandlers) === null || _b === void 0 ? void 0 : _b.bridge) {
        return "ios";
      } else {
        return "web";
      }
    };
    createCapacitor = (win) => {
      const capCustomPlatform = win.CapacitorCustomPlatform || null;
      const cap = win.Capacitor || {};
      const Plugins = cap.Plugins = cap.Plugins || {};
      const getPlatform = () => {
        return capCustomPlatform !== null ? capCustomPlatform.name : getPlatformId(win);
      };
      const isNativePlatform = () => getPlatform() !== "web";
      const isPluginAvailable = (pluginName) => {
        const plugin = registeredPlugins.get(pluginName);
        if (plugin === null || plugin === void 0 ? void 0 : plugin.platforms.has(getPlatform())) {
          return true;
        }
        if (getPluginHeader(pluginName)) {
          return true;
        }
        return false;
      };
      const getPluginHeader = (pluginName) => {
        var _a;
        return (_a = cap.PluginHeaders) === null || _a === void 0 ? void 0 : _a.find((h) => h.name === pluginName);
      };
      const handleError = (err) => win.console.error(err);
      const registeredPlugins = /* @__PURE__ */ new Map();
      const registerPlugin2 = (pluginName, jsImplementations = {}) => {
        const registeredPlugin = registeredPlugins.get(pluginName);
        if (registeredPlugin) {
          console.warn(`Capacitor plugin "${pluginName}" already registered. Cannot register plugins twice.`);
          return registeredPlugin.proxy;
        }
        const platform = getPlatform();
        const pluginHeader = getPluginHeader(pluginName);
        let jsImplementation;
        const loadPluginImplementation = async () => {
          if (!jsImplementation && platform in jsImplementations) {
            jsImplementation = typeof jsImplementations[platform] === "function" ? jsImplementation = await jsImplementations[platform]() : jsImplementation = jsImplementations[platform];
          } else if (capCustomPlatform !== null && !jsImplementation && "web" in jsImplementations) {
            jsImplementation = typeof jsImplementations["web"] === "function" ? jsImplementation = await jsImplementations["web"]() : jsImplementation = jsImplementations["web"];
          }
          return jsImplementation;
        };
        const createPluginMethod = (impl, prop) => {
          var _a, _b;
          if (pluginHeader) {
            const methodHeader = pluginHeader === null || pluginHeader === void 0 ? void 0 : pluginHeader.methods.find((m) => prop === m.name);
            if (methodHeader) {
              if (methodHeader.rtype === "promise") {
                return (options) => cap.nativePromise(pluginName, prop.toString(), options);
              } else {
                return (options, callback) => cap.nativeCallback(pluginName, prop.toString(), options, callback);
              }
            } else if (impl) {
              return (_a = impl[prop]) === null || _a === void 0 ? void 0 : _a.bind(impl);
            }
          } else if (impl) {
            return (_b = impl[prop]) === null || _b === void 0 ? void 0 : _b.bind(impl);
          } else {
            throw new CapacitorException(`"${pluginName}" plugin is not implemented on ${platform}`, ExceptionCode.Unimplemented);
          }
        };
        const createPluginMethodWrapper = (prop) => {
          let remove;
          const wrapper = (...args) => {
            const p = loadPluginImplementation().then((impl) => {
              const fn = createPluginMethod(impl, prop);
              if (fn) {
                const p2 = fn(...args);
                remove = p2 === null || p2 === void 0 ? void 0 : p2.remove;
                return p2;
              } else {
                throw new CapacitorException(`"${pluginName}.${prop}()" is not implemented on ${platform}`, ExceptionCode.Unimplemented);
              }
            });
            if (prop === "addListener") {
              p.remove = async () => remove();
            }
            return p;
          };
          wrapper.toString = () => `${prop.toString()}() { [capacitor code] }`;
          Object.defineProperty(wrapper, "name", {
            value: prop,
            writable: false,
            configurable: false
          });
          return wrapper;
        };
        const addListener = createPluginMethodWrapper("addListener");
        const removeListener = createPluginMethodWrapper("removeListener");
        const addListenerNative = (eventName, callback) => {
          const call2 = addListener({ eventName }, callback);
          const remove = async () => {
            const callbackId = await call2;
            removeListener({
              eventName,
              callbackId
            }, callback);
          };
          const p = new Promise((resolve) => call2.then(() => resolve({ remove })));
          p.remove = async () => {
            console.warn(`Using addListener() without 'await' is deprecated.`);
            await remove();
          };
          return p;
        };
        const proxy = new Proxy({}, {
          get(_, prop) {
            switch (prop) {
              // https://github.com/facebook/react/issues/20030
              case "$$typeof":
                return void 0;
              case "toJSON":
                return () => ({});
              case "addListener":
                return pluginHeader ? addListenerNative : addListener;
              case "removeListener":
                return removeListener;
              default:
                return createPluginMethodWrapper(prop);
            }
          }
        });
        Plugins[pluginName] = proxy;
        registeredPlugins.set(pluginName, {
          name: pluginName,
          proxy,
          platforms: /* @__PURE__ */ new Set([...Object.keys(jsImplementations), ...pluginHeader ? [platform] : []])
        });
        return proxy;
      };
      if (!cap.convertFileSrc) {
        cap.convertFileSrc = (filePath) => filePath;
      }
      cap.getPlatform = getPlatform;
      cap.handleError = handleError;
      cap.isNativePlatform = isNativePlatform;
      cap.isPluginAvailable = isPluginAvailable;
      cap.registerPlugin = registerPlugin2;
      cap.Exception = CapacitorException;
      cap.DEBUG = !!cap.DEBUG;
      cap.isLoggingEnabled = !!cap.isLoggingEnabled;
      return cap;
    };
    initCapacitorGlobal = (win) => win.Capacitor = createCapacitor(win);
    Capacitor = /* @__PURE__ */ initCapacitorGlobal(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : typeof global !== "undefined" ? global : {});
    registerPlugin = Capacitor.registerPlugin;
    WebPlugin = class {
      constructor() {
        this.listeners = {};
        this.retainedEventArguments = {};
        this.windowListeners = {};
      }
      addListener(eventName, listenerFunc) {
        let firstListener = false;
        const listeners = this.listeners[eventName];
        if (!listeners) {
          this.listeners[eventName] = [];
          firstListener = true;
        }
        this.listeners[eventName].push(listenerFunc);
        const windowListener = this.windowListeners[eventName];
        if (windowListener && !windowListener.registered) {
          this.addWindowListener(windowListener);
        }
        if (firstListener) {
          this.sendRetainedArgumentsForEvent(eventName);
        }
        const remove = async () => this.removeListener(eventName, listenerFunc);
        const p = Promise.resolve({ remove });
        return p;
      }
      async removeAllListeners() {
        this.listeners = {};
        for (const listener in this.windowListeners) {
          this.removeWindowListener(this.windowListeners[listener]);
        }
        this.windowListeners = {};
      }
      notifyListeners(eventName, data, retainUntilConsumed) {
        const listeners = this.listeners[eventName];
        if (!listeners) {
          if (retainUntilConsumed) {
            let args = this.retainedEventArguments[eventName];
            if (!args) {
              args = [];
            }
            args.push(data);
            this.retainedEventArguments[eventName] = args;
          }
          return;
        }
        listeners.forEach((listener) => listener(data));
      }
      hasListeners(eventName) {
        var _a;
        return !!((_a = this.listeners[eventName]) === null || _a === void 0 ? void 0 : _a.length);
      }
      registerWindowListener(windowEventName, pluginEventName) {
        this.windowListeners[pluginEventName] = {
          registered: false,
          windowEventName,
          pluginEventName,
          handler: (event) => {
            this.notifyListeners(pluginEventName, event);
          }
        };
      }
      unimplemented(msg = "not implemented") {
        return new Capacitor.Exception(msg, ExceptionCode.Unimplemented);
      }
      unavailable(msg = "not available") {
        return new Capacitor.Exception(msg, ExceptionCode.Unavailable);
      }
      async removeListener(eventName, listenerFunc) {
        const listeners = this.listeners[eventName];
        if (!listeners) {
          return;
        }
        const index = listeners.indexOf(listenerFunc);
        if (index !== -1) {
          this.listeners[eventName].splice(index, 1);
        }
        if (!this.listeners[eventName].length) {
          this.removeWindowListener(this.windowListeners[eventName]);
        }
      }
      addWindowListener(handle) {
        window.addEventListener(handle.windowEventName, handle.handler);
        handle.registered = true;
      }
      removeWindowListener(handle) {
        if (!handle) {
          return;
        }
        window.removeEventListener(handle.windowEventName, handle.handler);
        handle.registered = false;
      }
      sendRetainedArgumentsForEvent(eventName) {
        const args = this.retainedEventArguments[eventName];
        if (!args) {
          return;
        }
        delete this.retainedEventArguments[eventName];
        args.forEach((arg) => {
          this.notifyListeners(eventName, arg);
        });
      }
    };
    encode = (str) => encodeURIComponent(str).replace(/%(2[346B]|5E|60|7C)/g, decodeURIComponent).replace(/[()]/g, escape);
    decode = (str) => str.replace(/(%[\dA-F]{2})+/gi, decodeURIComponent);
    CapacitorCookiesPluginWeb = class extends WebPlugin {
      async getCookies() {
        const cookies = document.cookie;
        const cookieMap = {};
        cookies.split(";").forEach((cookie) => {
          if (cookie.length <= 0)
            return;
          let [key, value] = cookie.replace(/=/, "CAP_COOKIE").split("CAP_COOKIE");
          key = decode(key).trim();
          value = decode(value).trim();
          cookieMap[key] = value;
        });
        return cookieMap;
      }
      async setCookie(options) {
        try {
          const encodedKey = encode(options.key);
          const encodedValue = encode(options.value);
          const expires = options.expires ? `; expires=${options.expires.replace("expires=", "")}` : "";
          const path = (options.path || "/").replace("path=", "");
          const domain = options.url != null && options.url.length > 0 ? `domain=${options.url}` : "";
          document.cookie = `${encodedKey}=${encodedValue || ""}${expires}; path=${path}; ${domain};`;
        } catch (error) {
          return Promise.reject(error);
        }
      }
      async deleteCookie(options) {
        try {
          document.cookie = `${options.key}=; Max-Age=0`;
        } catch (error) {
          return Promise.reject(error);
        }
      }
      async clearCookies() {
        try {
          const cookies = document.cookie.split(";") || [];
          for (const cookie of cookies) {
            document.cookie = cookie.replace(/^ +/, "").replace(/=.*/, `=;expires=${(/* @__PURE__ */ new Date()).toUTCString()};path=/`);
          }
        } catch (error) {
          return Promise.reject(error);
        }
      }
      async clearAllCookies() {
        try {
          await this.clearCookies();
        } catch (error) {
          return Promise.reject(error);
        }
      }
    };
    CapacitorCookies = registerPlugin("CapacitorCookies", {
      web: () => new CapacitorCookiesPluginWeb()
    });
    readBlobAsBase64 = async (blob) => new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const base64String = reader.result;
        resolve(base64String.indexOf(",") >= 0 ? base64String.split(",")[1] : base64String);
      };
      reader.onerror = (error) => reject(error);
      reader.readAsDataURL(blob);
    });
    normalizeHttpHeaders = (headers = {}) => {
      const originalKeys = Object.keys(headers);
      const loweredKeys = Object.keys(headers).map((k) => k.toLocaleLowerCase());
      const normalized = loweredKeys.reduce((acc, key, index) => {
        acc[key] = headers[originalKeys[index]];
        return acc;
      }, {});
      return normalized;
    };
    buildUrlParams = (params, shouldEncode = true) => {
      if (!params)
        return null;
      const output = Object.entries(params).reduce((accumulator, entry) => {
        const [key, value] = entry;
        let encodedValue;
        let item;
        if (Array.isArray(value)) {
          item = "";
          value.forEach((str) => {
            encodedValue = shouldEncode ? encodeURIComponent(str) : str;
            item += `${key}=${encodedValue}&`;
          });
          item.slice(0, -1);
        } else {
          encodedValue = shouldEncode ? encodeURIComponent(value) : value;
          item = `${key}=${encodedValue}`;
        }
        return `${accumulator}&${item}`;
      }, "");
      return output.substr(1);
    };
    buildRequestInit = (options, extra = {}) => {
      const output = Object.assign({ method: options.method || "GET", headers: options.headers }, extra);
      const headers = normalizeHttpHeaders(options.headers);
      const type = headers["content-type"] || "";
      if (typeof options.data === "string") {
        output.body = options.data;
      } else if (type.includes("application/x-www-form-urlencoded")) {
        const params = new URLSearchParams();
        for (const [key, value] of Object.entries(options.data || {})) {
          params.set(key, value);
        }
        output.body = params.toString();
      } else if (type.includes("multipart/form-data") || options.data instanceof FormData) {
        const form = new FormData();
        if (options.data instanceof FormData) {
          options.data.forEach((value, key) => {
            form.append(key, value);
          });
        } else {
          for (const key of Object.keys(options.data)) {
            form.append(key, options.data[key]);
          }
        }
        output.body = form;
        const headers2 = new Headers(output.headers);
        headers2.delete("content-type");
        output.headers = headers2;
      } else if (type.includes("application/json") || typeof options.data === "object") {
        output.body = JSON.stringify(options.data);
      }
      return output;
    };
    CapacitorHttpPluginWeb = class extends WebPlugin {
      /**
       * Perform an Http request given a set of options
       * @param options Options to build the HTTP request
       */
      async request(options) {
        const requestInit = buildRequestInit(options, options.webFetchExtra);
        const urlParams = buildUrlParams(options.params, options.shouldEncodeUrlParams);
        const url = urlParams ? `${options.url}?${urlParams}` : options.url;
        const response = await fetch(url, requestInit);
        const contentType = response.headers.get("content-type") || "";
        let { responseType = "text" } = response.ok ? options : {};
        if (contentType.includes("application/json")) {
          responseType = "json";
        }
        let data;
        let blob;
        switch (responseType) {
          case "arraybuffer":
          case "blob":
            blob = await response.blob();
            data = await readBlobAsBase64(blob);
            break;
          case "json":
            data = await response.json();
            break;
          case "document":
          case "text":
          default:
            data = await response.text();
        }
        const headers = {};
        response.headers.forEach((value, key) => {
          headers[key] = value;
        });
        return {
          data,
          headers,
          status: response.status,
          url: response.url
        };
      }
      /**
       * Perform an Http GET request given a set of options
       * @param options Options to build the HTTP request
       */
      async get(options) {
        return this.request(Object.assign(Object.assign({}, options), { method: "GET" }));
      }
      /**
       * Perform an Http POST request given a set of options
       * @param options Options to build the HTTP request
       */
      async post(options) {
        return this.request(Object.assign(Object.assign({}, options), { method: "POST" }));
      }
      /**
       * Perform an Http PUT request given a set of options
       * @param options Options to build the HTTP request
       */
      async put(options) {
        return this.request(Object.assign(Object.assign({}, options), { method: "PUT" }));
      }
      /**
       * Perform an Http PATCH request given a set of options
       * @param options Options to build the HTTP request
       */
      async patch(options) {
        return this.request(Object.assign(Object.assign({}, options), { method: "PATCH" }));
      }
      /**
       * Perform an Http DELETE request given a set of options
       * @param options Options to build the HTTP request
       */
      async delete(options) {
        return this.request(Object.assign(Object.assign({}, options), { method: "DELETE" }));
      }
    };
    CapacitorHttp = registerPlugin("CapacitorHttp", {
      web: () => new CapacitorHttpPluginWeb()
    });
    (function(SystemBarsStyle2) {
      SystemBarsStyle2["Dark"] = "DARK";
      SystemBarsStyle2["Light"] = "LIGHT";
      SystemBarsStyle2["Default"] = "DEFAULT";
    })(SystemBarsStyle || (SystemBarsStyle = {}));
    (function(SystemBarType2) {
      SystemBarType2["StatusBar"] = "StatusBar";
      SystemBarType2["NavigationBar"] = "NavigationBar";
    })(SystemBarType || (SystemBarType = {}));
    SystemBarsPluginWeb = class extends WebPlugin {
      async setStyle() {
        this.unavailable("not available for web");
      }
      async setAnimation() {
        this.unavailable("not available for web");
      }
      async show() {
        this.unavailable("not available for web");
      }
      async hide() {
        this.unavailable("not available for web");
      }
    };
    SystemBars = registerPlugin("SystemBars", {
      web: () => new SystemBarsPluginWeb()
    });
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/errors.js
function createUserCancelledError(message) {
  const error = new Error(message);
  error.code = USER_CANCELLED_CODE;
  return error;
}
function inferUserCancelledError(message) {
  const normalized = message.toLowerCase();
  if (CANCELLED_PATTERNS.some((pattern) => normalized.includes(pattern))) {
    return createUserCancelledError(message);
  }
  return new Error(message);
}
var USER_CANCELLED_CODE, CANCELLED_PATTERNS;
var init_errors = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/errors.js"() {
    USER_CANCELLED_CODE = "USER_CANCELLED";
    CANCELLED_PATTERNS = [
      "access_denied",
      "access denied",
      "user_cancelled_authorize",
      "user_cancelled",
      "user cancelled",
      "user canceled",
      "login cancelled",
      "login canceled",
      "popup closed",
      "window was closed"
    ];
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/base.js
var BaseSocialLogin;
var init_base = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/base.js"() {
    init_dist();
    BaseSocialLogin = class extends WebPlugin {
      constructor() {
        super();
      }
      parseJwt(token) {
        const base64Url = token.split(".")[1];
        const base64 = base64Url.replace(/-/g, "+").replace(/_/g, "/");
        const jsonPayload = decodeURIComponent(atob(base64).split("").map((c) => {
          return "%" + ("00" + c.charCodeAt(0).toString(16)).slice(-2);
        }).join(""));
        return JSON.parse(jsonPayload);
      }
      async loadScript(src) {
        return new Promise((resolve, reject) => {
          const script = document.createElement("script");
          script.src = src;
          script.async = true;
          script.onload = () => {
            resolve();
          };
          script.onerror = reject;
          document.body.appendChild(script);
        });
      }
    };
    BaseSocialLogin.OAUTH_STATE_KEY = "social_login_oauth_pending";
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/oauth-popup-bridge.js
function getOAuthResultKey(nonce) {
  return `${OAUTH_RESULT_KEY_PREFIX}${nonce}`;
}
function getBroadcastChannelName(provider, nonceOrState) {
  if (provider === "oauth2")
    return `oauth2_${nonceOrState}`;
  if (provider === "twitter")
    return `twitter_oauth_${nonceOrState}`;
  if (provider === "telegram")
    return `telegram_oauth_${nonceOrState}`;
  return `google_oauth_${nonceOrState}`;
}
function markOAuthPopup(nonce) {
  try {
    sessionStorage.removeItem(OAUTH_DELIVERED_KEY);
    sessionStorage.setItem(OAUTH_POPUP_SESSION_KEY, nonce);
  } catch (_a) {
  }
}
function clearOAuthPopupMarker() {
  try {
    sessionStorage.removeItem(OAUTH_POPUP_SESSION_KEY);
  } catch (_a) {
  }
}
function isOAuthPopupContext() {
  if (typeof window === "undefined")
    return false;
  return !!window.opener || POPUP_WINDOW_NAMES.has(window.name) || !!sessionStorage.getItem(OAUTH_POPUP_SESSION_KEY);
}
function isPendingRedirectFlow(stateRaw) {
  var _a;
  try {
    return ((_a = JSON.parse(stateRaw)) === null || _a === void 0 ? void 0 : _a.flow) === "redirect";
  } catch (_b) {
    return false;
  }
}
function shouldAutoFinishOAuthRedirect() {
  const stateRaw = localStorage.getItem(OAUTH_STATE_KEY);
  if (!stateRaw)
    return false;
  if (isPendingRedirectFlow(stateRaw))
    return false;
  return isOAuthPopupContext();
}
function deliverOAuthResult(provider, nonceOrState, message) {
  try {
    if (sessionStorage.getItem(OAUTH_DELIVERED_KEY))
      return;
    sessionStorage.setItem(OAUTH_DELIVERED_KEY, "1");
  } catch (_a) {
  }
  try {
    if (window.opener) {
      window.opener.postMessage(message, window.location.origin);
    }
  } catch (_b) {
  }
  if (nonceOrState) {
    try {
      const channel = new BroadcastChannel(getBroadcastChannelName(provider, nonceOrState));
      channel.postMessage(message);
      channel.close();
    } catch (_c) {
    }
  }
  if (nonceOrState) {
    try {
      localStorage.setItem(getOAuthResultKey(nonceOrState), JSON.stringify(Object.assign(Object.assign({}, message), { _ts: Date.now() })));
    } catch (_d) {
    }
  }
}
function listenForOAuthResult(provider, nonceOrState, handlers) {
  const resultKey = getOAuthResultKey(nonceOrState);
  const channelName = getBroadcastChannelName(provider, nonceOrState);
  let broadcastChannel = null;
  try {
    broadcastChannel = new BroadcastChannel(channelName);
  } catch (_a) {
  }
  const processData = (data) => {
    if ((data === null || data === void 0 ? void 0 : data.source) && String(data.source).startsWith("angular"))
      return false;
    if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-response") {
      handlers.onResponse(data);
      return true;
    }
    if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-error") {
      handlers.onError(data.error || "User cancelled the OAuth flow", data.code);
      return true;
    }
    return false;
  };
  const handleMessage = (event) => {
    if (event.origin !== window.location.origin)
      return;
    processData(event.data);
  };
  const handleStorage = (event) => {
    if (event.key !== resultKey || !event.newValue)
      return;
    try {
      const data = JSON.parse(event.newValue);
      localStorage.removeItem(resultKey);
      processData(data);
    } catch (_a) {
    }
  };
  const handleBroadcast = (event) => {
    processData(event.data);
  };
  window.addEventListener("message", handleMessage);
  window.addEventListener("storage", handleStorage);
  if (broadcastChannel) {
    broadcastChannel.onmessage = handleBroadcast;
  }
  const pollInterval = window.setInterval(() => {
    try {
      const raw = localStorage.getItem(resultKey);
      if (!raw)
        return;
      localStorage.removeItem(resultKey);
      const data = JSON.parse(raw);
      processData(data);
    } catch (_a) {
    }
  }, 300);
  return () => {
    window.removeEventListener("message", handleMessage);
    window.removeEventListener("storage", handleStorage);
    clearInterval(pollInterval);
    if (broadcastChannel) {
      broadcastChannel.close();
    }
    try {
      localStorage.removeItem(resultKey);
    } catch (_a) {
    }
  };
}
var OAUTH_STATE_KEY, OAUTH_POPUP_SESSION_KEY, OAUTH_RESULT_KEY_PREFIX, OAUTH_DELIVERED_KEY, POPUP_WINDOW_NAMES;
var init_oauth_popup_bridge = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/oauth-popup-bridge.js"() {
    OAUTH_STATE_KEY = "social_login_oauth_pending";
    OAUTH_POPUP_SESSION_KEY = "social_login_oauth_popup";
    OAUTH_RESULT_KEY_PREFIX = "social_login_oauth_result_";
    OAUTH_DELIVERED_KEY = "social_login_oauth_delivered";
    POPUP_WINDOW_NAMES = /* @__PURE__ */ new Set([
      "OAuth2Login",
      "XLogin",
      "Google Sign In",
      "Authorization",
      "TelegramLogin"
    ]);
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/google-provider.js
var GOOGLE_OFFLINE_REFRESH_MESSAGE, GoogleSocialLogin;
var init_google_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/google-provider.js"() {
    init_base();
    init_errors();
    init_oauth_popup_bridge();
    GOOGLE_OFFLINE_REFRESH_MESSAGE = "Google refresh() is not available when using offline mode. Offline mode only returns serverAuthCode for backend token exchange. Send serverAuthCode to your backend and refresh tokens there, or switch google.mode to 'online' for client-side refresh.";
    GoogleSocialLogin = class extends BaseSocialLogin {
      constructor() {
        super(...arguments);
        this.clientId = null;
        this.loginType = "online";
        this.GOOGLE_TOKEN_REQUEST_URL = "https://www.googleapis.com/oauth2/v3/tokeninfo";
        this.GOOGLE_STATE_KEY = "capgo_social_login_google_state";
      }
      async initialize(clientId, mode, hostedDomain, redirectUrl) {
        this.clientId = clientId;
        if (mode) {
          this.loginType = mode;
        }
        this.hostedDomain = hostedDomain;
        this.redirectUrl = redirectUrl;
      }
      async login(options) {
        if (!this.clientId) {
          throw new Error("Google Client ID not set. Call initialize() first.");
        }
        let scopes = options.scopes || [];
        if (scopes.length > 0) {
          if (!scopes.includes("https://www.googleapis.com/auth/userinfo.email")) {
            scopes.push("https://www.googleapis.com/auth/userinfo.email");
          }
          if (!scopes.includes("https://www.googleapis.com/auth/userinfo.profile")) {
            scopes.push("https://www.googleapis.com/auth/userinfo.profile");
          }
          if (!scopes.includes("openid")) {
            scopes.push("openid");
          }
        } else {
          scopes = [
            "https://www.googleapis.com/auth/userinfo.email",
            "https://www.googleapis.com/auth/userinfo.profile",
            "openid"
          ];
        }
        const nonce = options.nonce || Math.random().toString(36).substring(2);
        return this.traditionalOAuth({
          scopes,
          nonce,
          hostedDomain: this.hostedDomain,
          prompt: options.prompt
        });
      }
      async logout() {
        if (this.loginType === "offline") {
          return Promise.reject("Offline login doesn't store tokens. logout is not available");
        }
        const state = this.getGoogleState();
        if (!state)
          return;
        await this.rawLogoutGoogle(state.accessToken);
      }
      async isLoggedIn() {
        if (this.loginType === "offline") {
          return Promise.reject("Offline login doesn't store tokens. isLoggedIn is not available");
        }
        const state = this.getGoogleState();
        if (!state)
          return { isLoggedIn: false };
        try {
          const isValidAccessToken = await this.accessTokenIsValid(state.accessToken);
          const isValidIdToken = this.idTokenValid(state.idToken);
          if (isValidAccessToken && isValidIdToken) {
            return { isLoggedIn: true };
          } else {
            try {
              await this.rawLogoutGoogle(state.accessToken, false);
            } catch (e) {
              console.error("Access token is not valid, but cannot logout", e);
            }
            return { isLoggedIn: false };
          }
        } catch (e) {
          return Promise.reject(e);
        }
      }
      async getAuthorizationCode() {
        if (this.loginType === "offline") {
          return Promise.reject("Offline login doesn't store tokens. getAuthorizationCode is not available");
        }
        const state = this.getGoogleState();
        if (!state)
          throw new Error("No Google authorization code available");
        try {
          const isValidAccessToken = await this.accessTokenIsValid(state.accessToken);
          const isValidIdToken = this.idTokenValid(state.idToken);
          if (isValidAccessToken && isValidIdToken) {
            return { accessToken: state.accessToken, jwt: state.idToken };
          } else {
            try {
              await this.rawLogoutGoogle(state.accessToken, false);
            } catch (e) {
              console.error("Access token is not valid, but cannot logout", e);
            }
            throw new Error("No Google authorization code available");
          }
        } catch (e) {
          return Promise.reject(e);
        }
      }
      async refresh() {
        if (this.loginType === "offline") {
          console.warn(`[SocialLogin] ${GOOGLE_OFFLINE_REFRESH_MESSAGE}`);
          return Promise.reject(new Error(GOOGLE_OFFLINE_REFRESH_MESSAGE));
        }
        return Promise.reject(new Error("Google refresh is not implemented on web. Use login() again to obtain a new token."));
      }
      handleOAuthRedirect(url) {
        const paramsRaw = url.searchParams;
        const errorInParams = paramsRaw.get("error");
        if (errorInParams) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          const errorDescription = paramsRaw.get("error_description") || errorInParams;
          return { error: errorDescription };
        }
        const code = paramsRaw.get("code");
        if (code && paramsRaw.has("scope")) {
          return {
            provider: "google",
            result: {
              serverAuthCode: code,
              responseType: "offline"
            }
          };
        }
        const hash = url.hash.substring(1);
        if (!hash)
          return null;
        const params = new URLSearchParams(hash);
        const error = params.get("error");
        if (error) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          const errorDescription = params.get("error_description") || error;
          return { error: errorDescription };
        }
        const accessToken = params.get("access_token");
        const idToken = params.get("id_token");
        if (accessToken && idToken) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          const profile = this.parseJwt(idToken);
          return {
            provider: "google",
            result: {
              accessToken: {
                token: accessToken
              },
              idToken,
              profile: {
                email: profile.email || null,
                familyName: profile.family_name || null,
                givenName: profile.given_name || null,
                id: profile.sub || null,
                name: profile.name || null,
                imageUrl: profile.picture || null
              },
              responseType: "online"
            }
          };
        }
        return null;
      }
      async accessTokenIsValid(accessToken) {
        const url = `${this.GOOGLE_TOKEN_REQUEST_URL}?access_token=${encodeURIComponent(accessToken)}`;
        try {
          const response = await fetch(url);
          if (!response.ok) {
            console.log(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response not successful. Status code: ${response.status}. Assuming that the token is not valid`);
            return false;
          }
          const responseBody = await response.text();
          if (!responseBody) {
            console.error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response body is null`);
            throw new Error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response body is null`);
          }
          let jsonObject;
          try {
            jsonObject = JSON.parse(responseBody);
          } catch (e) {
            console.error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response body is not valid JSON. Error: ${e}`);
            throw new Error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response body is not valid JSON. Error: ${e}`, { cause: e });
          }
          const expiresInStr = jsonObject["expires_in"];
          if (expiresInStr === void 0 || expiresInStr === null) {
            console.error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response JSON does not include 'expires_in'.`);
            throw new Error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. Response JSON does not include 'expires_in'.`);
          }
          let expiresInInt;
          try {
            expiresInInt = parseInt(expiresInStr, 10);
            if (isNaN(expiresInInt)) {
              throw new Error(`'expires_in' is not a valid integer`);
            }
          } catch (e) {
            console.error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. 'expires_in': ${expiresInStr} is not a valid integer. Error: ${e}`);
            throw new Error(`Invalid response from ${this.GOOGLE_TOKEN_REQUEST_URL}. 'expires_in': ${expiresInStr} is not a valid integer. Error: ${e}`, { cause: e });
          }
          return expiresInInt > 5;
        } catch (error) {
          console.error(error);
          throw error;
        }
      }
      idTokenValid(idToken) {
        try {
          const parsed = this.parseJwt(idToken);
          const currentTime = Math.ceil(Date.now() / 1e3) + 5;
          return parsed.exp && currentTime < parsed.exp;
        } catch (_a) {
          return false;
        }
      }
      async rawLogoutGoogle(accessToken, tokenValid = null) {
        if (tokenValid === null) {
          tokenValid = await this.accessTokenIsValid(accessToken);
        }
        if (tokenValid === true) {
          try {
            await fetch(`https://accounts.google.com/o/oauth2/revoke?token=${encodeURIComponent(accessToken)}`);
            this.clearStateGoogle();
          } catch (_a) {
          }
          return;
        } else {
          this.clearStateGoogle();
          return;
        }
      }
      persistStateGoogle(accessToken, idToken) {
        try {
          window.localStorage.setItem(this.GOOGLE_STATE_KEY, JSON.stringify({ accessToken, idToken }));
        } catch (e) {
          console.error("Cannot persist state google", e);
        }
      }
      clearStateGoogle() {
        try {
          window.localStorage.removeItem(this.GOOGLE_STATE_KEY);
        } catch (e) {
          console.error("Cannot clear state google", e);
        }
      }
      getGoogleState() {
        try {
          const state = window.localStorage.getItem(this.GOOGLE_STATE_KEY);
          if (!state)
            return null;
          const { accessToken, idToken } = JSON.parse(state);
          return { accessToken, idToken };
        } catch (e) {
          console.error("Cannot get state google", e);
          return null;
        }
      }
      async traditionalOAuth({ scopes, hostedDomain, nonce, prompt }) {
        var _a;
        const uniqueScopes = [.../* @__PURE__ */ new Set([...scopes || [], "openid"])];
        const params = new URLSearchParams(Object.assign(Object.assign({ client_id: (_a = this.clientId) !== null && _a !== void 0 ? _a : "", redirect_uri: this.redirectUrl || window.location.origin + window.location.pathname, response_type: this.loginType === "offline" ? "code" : "token id_token", scope: uniqueScopes.join(" ") }, nonce && { nonce }), { include_granted_scopes: "true", state: "popup" }));
        if (hostedDomain !== void 0) {
          params.append("hd", hostedDomain);
        }
        if (prompt !== void 0) {
          params.append("prompt", prompt);
        }
        const url = `https://accounts.google.com/o/oauth2/v2/auth?${params.toString()}`;
        const width = 500;
        const height = 600;
        const left = window.screenX + (window.outerWidth - width) / 2;
        const top = window.screenY + (window.outerHeight - height) / 2;
        localStorage.setItem(BaseSocialLogin.OAUTH_STATE_KEY, JSON.stringify({ provider: "google", loginType: this.loginType, nonce }));
        markOAuthPopup(nonce);
        const popup = window.open(url, "Google Sign In", `width=${width},height=${height},left=${left},top=${top},popup=1`);
        let popupClosedInterval;
        let timeoutHandle;
        let removeOAuthListener = null;
        return new Promise((resolve, reject) => {
          if (!popup) {
            reject(new Error("Failed to open popup"));
            return;
          }
          let settled = false;
          let coopErrorDetected = false;
          const cleanup = (shouldClose = false) => {
            clearInterval(popupClosedInterval);
            clearTimeout(timeoutHandle);
            if (removeOAuthListener) {
              removeOAuthListener();
              removeOAuthListener = null;
            }
            if (shouldClose) {
              try {
                popup.close();
              } catch (_a2) {
              }
            }
          };
          const settle = (shouldClose, action) => {
            if (settled)
              return;
            settled = true;
            cleanup(shouldClose);
            action();
          };
          const processOAuthResponse = (data) => {
            if (this.loginType === "online") {
              const { accessToken, idToken } = data;
              if (accessToken && idToken) {
                const profile = this.parseJwt(idToken);
                this.persistStateGoogle(accessToken.token, idToken);
                settle(true, () => {
                  resolve({
                    provider: "google",
                    result: {
                      accessToken: {
                        token: accessToken.token
                      },
                      idToken,
                      profile: {
                        email: profile.email || null,
                        familyName: profile.family_name || null,
                        givenName: profile.given_name || null,
                        id: profile.sub || null,
                        name: profile.name || null,
                        imageUrl: profile.picture || null
                      },
                      responseType: "online"
                    }
                  });
                });
              } else {
                settle(true, () => {
                  reject(new Error("Invalid OAuth response: missing accessToken or idToken"));
                });
              }
            } else {
              const { serverAuthCode } = data;
              if (!serverAuthCode) {
                settle(true, () => {
                  reject(new Error("Invalid OAuth response: missing serverAuthCode"));
                });
                return;
              }
              settle(true, () => {
                resolve({
                  provider: "google",
                  result: {
                    responseType: "offline",
                    serverAuthCode
                  }
                });
              });
            }
          };
          removeOAuthListener = listenForOAuthResult("google", nonce, {
            onResponse: processOAuthResponse,
            onError: (errorMessage) => {
              settle(true, () => {
                reject(inferUserCancelledError(errorMessage));
              });
            }
          });
          timeoutHandle = setTimeout(() => {
            settle(true, () => {
              reject(new Error("OAuth timeout"));
            });
          }, 3e5);
          popupClosedInterval = setInterval(() => {
            if (coopErrorDetected)
              return;
            try {
              if (popup.closed) {
                settle(false, () => {
                  reject(createUserCancelledError("Popup closed"));
                });
              }
            } catch (_a2) {
              coopErrorDetected = true;
            }
          }, 1e3);
        });
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/oauth2-provider.js
var normalizeOAuthParamName, OAuth2SocialLogin;
var init_oauth2_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/oauth2-provider.js"() {
    init_tslib_es6();
    init_base();
    init_errors();
    normalizeOAuthParamName = (value, fallback) => {
      if (typeof value !== "string") {
        return fallback;
      }
      const trimmed = value.trim();
      return trimmed.length > 0 ? trimmed : fallback;
    };
    OAuth2SocialLogin = class extends BaseSocialLogin {
      constructor() {
        super();
        this.providers = /* @__PURE__ */ new Map();
        this.TOKENS_KEY_PREFIX = "capgo_social_login_oauth2_tokens_";
        this.STATE_PREFIX = "capgo_social_login_oauth2_state_";
        this.CONFIG_KEY_PREFIX = "capgo_social_login_oauth2_config_";
        this.restoreConfigurationsFromStorage();
      }
      normalizeScopeValue(scope) {
        if (!scope)
          return "";
        if (typeof scope === "string")
          return scope;
        if (Array.isArray(scope))
          return scope.filter(Boolean).join(" ");
        return "";
      }
      normalizeConfig(providerId, config) {
        var _a, _b, _c, _d, _e, _f, _g, _h;
        const appId = (_a = config.appId) !== null && _a !== void 0 ? _a : config.clientId;
        const authorizationBaseUrl = (_b = config.authorizationBaseUrl) !== null && _b !== void 0 ? _b : config.authorizationEndpoint;
        const accessTokenEndpoint = (_c = config.accessTokenEndpoint) !== null && _c !== void 0 ? _c : config.tokenEndpoint;
        const logoutUrl = (_d = config.logoutUrl) !== null && _d !== void 0 ? _d : config.endSessionEndpoint;
        const scopeSource = (_e = config.scope) !== null && _e !== void 0 ? _e : config.scopes;
        if (!appId) {
          throw new Error(`OAuth2 provider '${providerId}' requires appId (or clientId).`);
        }
        if (!config.redirectUrl) {
          throw new Error(`OAuth2 provider '${providerId}' requires redirectUrl.`);
        }
        if (!authorizationBaseUrl && !config.issuerUrl) {
          throw new Error(`OAuth2 provider '${providerId}' requires authorizationBaseUrl (or authorizationEndpoint) or issuerUrl.`);
        }
        return {
          appId,
          clientSecret: config.clientSecret,
          clientIdParamName: normalizeOAuthParamName(config.clientIdParamName, "client_id"),
          clientSecretParamName: normalizeOAuthParamName(config.clientSecretParamName, "client_secret"),
          issuerUrl: config.issuerUrl,
          authorizationBaseUrl,
          accessTokenEndpoint,
          redirectUrl: config.redirectUrl,
          resourceUrl: config.resourceUrl,
          responseType: (_f = config.responseType) !== null && _f !== void 0 ? _f : "code",
          pkceEnabled: (_g = config.pkceEnabled) !== null && _g !== void 0 ? _g : true,
          scope: this.normalizeScopeValue(scopeSource),
          additionalParameters: config.additionalParameters,
          loginHint: config.loginHint,
          prompt: config.prompt,
          additionalTokenParameters: config.additionalTokenParameters,
          additionalResourceHeaders: config.additionalResourceHeaders,
          logoutUrl,
          postLogoutRedirectUrl: config.postLogoutRedirectUrl,
          additionalLogoutParameters: config.additionalLogoutParameters,
          logsEnabled: (_h = config.logsEnabled) !== null && _h !== void 0 ? _h : false
        };
      }
      async ensureDiscovered(providerId) {
        const config = this.providers.get(providerId);
        if (!(config === null || config === void 0 ? void 0 : config.issuerUrl))
          return;
        if (config.authorizationBaseUrl && config.accessTokenEndpoint)
          return;
        const issuer = config.issuerUrl.replace(/\/+$/, "");
        const discoveryUrl = `${issuer}/.well-known/openid-configuration`;
        const resp = await fetch(discoveryUrl);
        if (!resp.ok) {
          const text = await resp.text().catch(() => "");
          throw new Error(`OAuth2 discovery failed (${resp.status}): ${text || discoveryUrl}`);
        }
        const payload = await resp.json();
        const authorizationEndpoint = payload["authorization_endpoint"];
        const tokenEndpoint = payload["token_endpoint"];
        const endSessionEndpoint = payload["end_session_endpoint"];
        if (!config.authorizationBaseUrl && typeof authorizationEndpoint === "string") {
          config.authorizationBaseUrl = authorizationEndpoint;
        }
        if (!config.accessTokenEndpoint && typeof tokenEndpoint === "string") {
          config.accessTokenEndpoint = tokenEndpoint;
        }
        if (!config.logoutUrl && typeof endSessionEndpoint === "string") {
          config.logoutUrl = endSessionEndpoint;
        }
        if (config.logsEnabled) {
          console.log(`[OAuth2:${providerId}] Discovery resolved`, {
            authorizationBaseUrl: config.authorizationBaseUrl,
            accessTokenEndpoint: config.accessTokenEndpoint,
            logoutUrl: config.logoutUrl
          });
        }
        this.persistConfiguration(providerId, config);
      }
      /**
       * Initialize multiple OAuth2 providers
       */
      async initializeProviders(configs) {
        for (const [providerId, config] of Object.entries(configs)) {
          const internalConfig = this.normalizeConfig(providerId, config);
          this.providers.set(providerId, internalConfig);
          if (internalConfig.logsEnabled) {
            console.log(`[OAuth2:${providerId}] Initialized with config:`, {
              appId: internalConfig.appId,
              issuerUrl: internalConfig.issuerUrl,
              authorizationBaseUrl: internalConfig.authorizationBaseUrl,
              redirectUrl: internalConfig.redirectUrl,
              responseType: internalConfig.responseType,
              pkceEnabled: internalConfig.pkceEnabled
            });
          }
          await this.ensureDiscovered(providerId);
          this.persistConfiguration(providerId, internalConfig);
        }
      }
      normalizeStoredConfig(config) {
        return Object.assign(Object.assign({}, config), { clientIdParamName: normalizeOAuthParamName(config.clientIdParamName, "client_id"), clientSecretParamName: normalizeOAuthParamName(config.clientSecretParamName, "client_secret") });
      }
      getProvider(providerId) {
        const config = this.providers.get(providerId);
        if (!config) {
          throw new Error(`OAuth2 provider '${providerId}' not configured. Call initialize() first.`);
        }
        config.clientIdParamName = normalizeOAuthParamName(config.clientIdParamName, "client_id");
        config.clientSecretParamName = normalizeOAuthParamName(config.clientSecretParamName, "client_secret");
        return config;
      }
      getTokensKey(providerId) {
        return `${this.TOKENS_KEY_PREFIX}${providerId}`;
      }
      getConfigKey(providerId) {
        return `${this.CONFIG_KEY_PREFIX}${providerId}`;
      }
      persistConfiguration(providerId, config) {
        try {
          localStorage.setItem(this.getConfigKey(providerId), JSON.stringify(config));
        } catch (err) {
          console.warn(`Failed to persist OAuth2 configuration for provider '${providerId}'`, err);
        }
      }
      restoreConfigurationsFromStorage() {
        const keys = Object.keys(localStorage);
        for (const key of keys) {
          if (key.startsWith(this.CONFIG_KEY_PREFIX)) {
            const providerId = key.substring(this.CONFIG_KEY_PREFIX.length);
            try {
              const raw = localStorage.getItem(key);
              if (raw) {
                const config = this.normalizeStoredConfig(JSON.parse(raw));
                this.providers.set(providerId, config);
              }
            } catch (err) {
              console.warn(`Failed to restore OAuth2 configuration for provider '${providerId}'`, err);
            }
          }
        }
      }
      async login(options) {
        var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k;
        const { providerId } = options;
        const config = this.getProvider(providerId);
        await this.ensureDiscovered(providerId);
        const redirectUri = (_a = options.redirectUrl) !== null && _a !== void 0 ? _a : config.redirectUrl;
        const scope = this.normalizeScopeValue((_c = (_b = options.scope) !== null && _b !== void 0 ? _b : options.scopes) !== null && _c !== void 0 ? _c : config.scope);
        const state = (_d = options.state) !== null && _d !== void 0 ? _d : this.generateState();
        const codeVerifier = (_e = options.codeVerifier) !== null && _e !== void 0 ? _e : this.generateCodeVerifier();
        const params = new URLSearchParams({
          response_type: config.responseType,
          [config.clientIdParamName]: config.appId,
          redirect_uri: redirectUri,
          state
        });
        if (scope) {
          params.set("scope", scope);
        }
        const mergedAdditionalParams = Object.assign(Object.assign({}, (_f = config.additionalParameters) !== null && _f !== void 0 ? _f : {}), (_g = options.additionalParameters) !== null && _g !== void 0 ? _g : {});
        const loginHint = (_h = options.loginHint) !== null && _h !== void 0 ? _h : config.loginHint;
        const prompt = (_j = options.prompt) !== null && _j !== void 0 ? _j : config.prompt;
        if (loginHint && !("login_hint" in mergedAdditionalParams)) {
          mergedAdditionalParams.login_hint = loginHint;
        }
        if (prompt && !("prompt" in mergedAdditionalParams)) {
          mergedAdditionalParams.prompt = prompt;
        }
        if (config.responseType === "code" && config.pkceEnabled) {
          const codeChallenge = await this.generateCodeChallenge(codeVerifier);
          params.set("code_challenge", codeChallenge);
          params.set("code_challenge_method", "S256");
        }
        for (const [key, value] of Object.entries(mergedAdditionalParams)) {
          if (value !== void 0) {
            params.set(key, value);
          }
        }
        this.persistPendingLogin(state, {
          providerId,
          codeVerifier,
          redirectUri,
          scope
        });
        localStorage.setItem(BaseSocialLogin.OAUTH_STATE_KEY, JSON.stringify({ provider: "oauth2", providerId, state, flow: (_k = options.flow) !== null && _k !== void 0 ? _k : "popup" }));
        if (!config.authorizationBaseUrl) {
          throw new Error(`OAuth2 provider '${providerId}' is missing authorizationBaseUrl (discovery may have failed).`);
        }
        const authUrl = `${config.authorizationBaseUrl}?${params.toString()}`;
        if (config.logsEnabled) {
          console.log(`[OAuth2:${providerId}] Opening authorization URL:`, authUrl);
        }
        if (options.flow === "redirect") {
          window.location.assign(authUrl);
          return new Promise(() => {
          });
        }
        const width = 500;
        const height = 650;
        const left = window.screenX + (window.outerWidth - width) / 2;
        const top = window.screenY + (window.outerHeight - height) / 2;
        const popup = window.open(authUrl, "OAuth2Login", `width=${width},height=${height},left=${left},top=${top},popup=1`);
        return new Promise((resolve, reject) => {
          if (!popup) {
            reject(new Error("Unable to open login window. Please allow popups."));
            return;
          }
          const channelName = `oauth2_${state}`;
          let broadcastChannel = null;
          try {
            broadcastChannel = new BroadcastChannel(channelName);
          } catch (_a2) {
            if (config.logsEnabled) {
              console.log(`[OAuth2:${providerId}] BroadcastChannel not supported, using postMessage only`);
            }
          }
          const cleanup = (messageHandler2, timeoutHandle2, intervalHandle) => {
            window.removeEventListener("message", messageHandler2);
            clearTimeout(timeoutHandle2);
            clearInterval(intervalHandle);
            if (broadcastChannel) {
              broadcastChannel.close();
            }
          };
          const handleOAuthMessage = (data) => {
            if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-response") {
              if ((data === null || data === void 0 ? void 0 : data.provider) && data.provider !== "oauth2") {
                return false;
              }
              if ((data === null || data === void 0 ? void 0 : data.providerId) && data.providerId !== providerId) {
                return false;
              }
              cleanup(messageHandler, timeoutHandle, popupClosedInterval);
              const _a2 = data, { provider: _ignoredProvider, type: _ignoredType } = _a2, payload = __rest(_a2, ["provider", "type"]);
              resolve({
                provider: "oauth2",
                result: payload
              });
              return true;
            } else if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-error") {
              if ((data === null || data === void 0 ? void 0 : data.provider) && data.provider !== "oauth2") {
                return false;
              }
              cleanup(messageHandler, timeoutHandle, popupClosedInterval);
              reject(inferUserCancelledError(data.error || "OAuth2 login was cancelled."));
              return true;
            }
            return false;
          };
          if (broadcastChannel) {
            broadcastChannel.onmessage = (event) => {
              handleOAuthMessage(event.data);
            };
          }
          const messageHandler = (event) => {
            if (event.origin !== window.location.origin) {
              return;
            }
            handleOAuthMessage(event.data);
          };
          window.addEventListener("message", messageHandler);
          const timeoutHandle = window.setTimeout(() => {
            cleanup(messageHandler, timeoutHandle, popupClosedInterval);
            try {
              popup.close();
            } catch (_a2) {
            }
            reject(new Error("OAuth2 login timed out."));
          }, 3e5);
          const popupClosedInterval = window.setInterval(() => {
            try {
              if (popup.closed) {
                cleanup(messageHandler, timeoutHandle, popupClosedInterval);
                reject(createUserCancelledError("OAuth2 login window was closed."));
              }
            } catch (_a2) {
              clearInterval(popupClosedInterval);
              if (config.logsEnabled) {
                console.log(`[OAuth2:${providerId}] Cannot check popup.closed due to cross-origin restrictions. Relying on message handlers and timeout.`);
              }
            }
          }, 1e3);
        });
      }
      async logout(providerId) {
        await this.ensureDiscovered(providerId);
        const config = this.providers.get(providerId);
        const stored = this.getStoredTokens(providerId);
        localStorage.removeItem(this.getTokensKey(providerId));
        if (config === null || config === void 0 ? void 0 : config.logoutUrl) {
          try {
            const url = new URL(config.logoutUrl);
            if (stored === null || stored === void 0 ? void 0 : stored.idToken) {
              url.searchParams.set("id_token_hint", stored.idToken);
            }
            const postLogout = config.postLogoutRedirectUrl;
            if (postLogout) {
              url.searchParams.set("post_logout_redirect_uri", postLogout);
            }
            if (config.additionalLogoutParameters) {
              for (const [k, v] of Object.entries(config.additionalLogoutParameters)) {
                url.searchParams.set(k, v);
              }
            }
            window.open(url.toString(), "_blank");
          } catch (_a) {
            window.open(config.logoutUrl, "_blank");
          }
        }
      }
      async isLoggedIn(providerId) {
        const tokens = this.getStoredTokens(providerId);
        if (!tokens) {
          return { isLoggedIn: false };
        }
        const isValid = tokens.expiresAt > Date.now();
        if (!isValid) {
          localStorage.removeItem(this.getTokensKey(providerId));
        }
        return { isLoggedIn: isValid };
      }
      async getAuthorizationCode(providerId) {
        const tokens = this.getStoredTokens(providerId);
        if (!tokens) {
          throw new Error(`OAuth2 access token is not available for provider '${providerId}'.`);
        }
        return {
          accessToken: tokens.accessToken,
          jwt: tokens.idToken
        };
      }
      async refresh(providerId) {
        await this.refreshToken(providerId);
      }
      async refreshToken(providerId, refreshToken, additionalParameters) {
        var _a, _b, _c, _d, _e, _f;
        await this.ensureDiscovered(providerId);
        const config = this.getProvider(providerId);
        const stored = this.getStoredTokens(providerId);
        const effectiveRefreshToken = refreshToken !== null && refreshToken !== void 0 ? refreshToken : stored === null || stored === void 0 ? void 0 : stored.refreshToken;
        if (!effectiveRefreshToken) {
          throw new Error(`No OAuth2 refresh token is available for provider '${providerId}'. Include offline_access scope to receive one.`);
        }
        if (!config.accessTokenEndpoint) {
          throw new Error(`No accessTokenEndpoint configured for provider '${providerId}'.`);
        }
        const tokenResponse = await this.refreshWithRefreshToken(providerId, effectiveRefreshToken, additionalParameters);
        const expiresAt = tokenResponse.expires_in ? Date.now() + tokenResponse.expires_in * 1e3 : Date.now() + 36e5;
        const scopeArray = (_c = (_b = (_a = tokenResponse.scope) === null || _a === void 0 ? void 0 : _a.split(" ").filter(Boolean)) !== null && _b !== void 0 ? _b : stored === null || stored === void 0 ? void 0 : stored.scope) !== null && _c !== void 0 ? _c : [];
        let resourceData = null;
        if (config.resourceUrl) {
          resourceData = await this.fetchResource(providerId, tokenResponse.access_token);
        }
        const nextRefreshToken = (_d = tokenResponse.refresh_token) !== null && _d !== void 0 ? _d : effectiveRefreshToken;
        this.persistTokens(providerId, {
          accessToken: tokenResponse.access_token,
          refreshToken: nextRefreshToken,
          idToken: tokenResponse.id_token,
          expiresAt,
          scope: scopeArray,
          tokenType: tokenResponse.token_type
        });
        return {
          providerId,
          accessToken: {
            token: tokenResponse.access_token,
            tokenType: tokenResponse.token_type,
            expires: new Date(expiresAt).toISOString(),
            refreshToken: nextRefreshToken
          },
          idToken: (_e = tokenResponse.id_token) !== null && _e !== void 0 ? _e : null,
          refreshToken: nextRefreshToken !== null && nextRefreshToken !== void 0 ? nextRefreshToken : null,
          resourceData,
          scope: scopeArray,
          tokenType: tokenResponse.token_type,
          expiresIn: (_f = tokenResponse.expires_in) !== null && _f !== void 0 ? _f : null
        };
      }
      async handleOAuthRedirect(url, expectedState) {
        var _a, _b, _c, _d, _e;
        const params = new URLSearchParams(url.search);
        const hashParams = new URLSearchParams(url.hash.slice(1));
        hashParams.forEach((value, key) => {
          params.set(key, value);
        });
        const stateFromUrl = expectedState !== null && expectedState !== void 0 ? expectedState : params.get("state");
        if (!stateFromUrl) {
          return null;
        }
        const pending = this.consumePendingLogin(stateFromUrl);
        if (!pending) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "OAuth2 login session expired or state mismatch." };
        }
        const { providerId } = pending;
        await this.ensureDiscovered(providerId);
        const config = this.providers.get(providerId);
        if (!config) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: `OAuth2 provider '${providerId}' configuration not found.` };
        }
        const error = params.get("error");
        if (error) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: params.get("error_description") || error };
        }
        try {
          let tokenResponse;
          if (params.has("code")) {
            const code = params.get("code");
            if (!code) {
              localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
              return { error: "OAuth2 authorization code missing from redirect." };
            }
            tokenResponse = await this.exchangeAuthorizationCode(providerId, code, pending);
          } else if (params.has("access_token")) {
            tokenResponse = {
              access_token: params.get("access_token"),
              token_type: params.get("token_type") || "bearer",
              expires_in: params.has("expires_in") ? parseInt(params.get("expires_in"), 10) : void 0,
              scope: params.get("scope") || void 0,
              id_token: params.get("id_token") || void 0
            };
          } else {
            localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
            return { error: "No authorization code or access token in redirect." };
          }
          const expiresAt = tokenResponse.expires_in ? Date.now() + tokenResponse.expires_in * 1e3 : Date.now() + 36e5;
          const scopeArray = (_b = (_a = tokenResponse.scope) === null || _a === void 0 ? void 0 : _a.split(" ").filter(Boolean)) !== null && _b !== void 0 ? _b : [];
          let resourceData = null;
          if (config.resourceUrl) {
            resourceData = await this.fetchResource(providerId, tokenResponse.access_token);
          }
          this.persistTokens(providerId, {
            accessToken: tokenResponse.access_token,
            refreshToken: tokenResponse.refresh_token,
            idToken: tokenResponse.id_token,
            expiresAt,
            scope: scopeArray,
            tokenType: tokenResponse.token_type
          });
          return {
            provider: "oauth2",
            result: {
              providerId,
              accessToken: {
                token: tokenResponse.access_token,
                tokenType: tokenResponse.token_type,
                expires: new Date(expiresAt).toISOString(),
                refreshToken: tokenResponse.refresh_token
              },
              idToken: (_c = tokenResponse.id_token) !== null && _c !== void 0 ? _c : null,
              refreshToken: (_d = tokenResponse.refresh_token) !== null && _d !== void 0 ? _d : null,
              resourceData,
              scope: scopeArray,
              tokenType: tokenResponse.token_type,
              expiresIn: (_e = tokenResponse.expires_in) !== null && _e !== void 0 ? _e : null
            }
          };
        } catch (err) {
          if (err instanceof Error) {
            return { error: err.message };
          }
          return { error: "OAuth2 login failed unexpectedly." };
        } finally {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
        }
      }
      async exchangeAuthorizationCode(providerId, code, pending) {
        const config = this.getProvider(providerId);
        if (!config.accessTokenEndpoint) {
          throw new Error(`No accessTokenEndpoint configured for provider '${providerId}'.`);
        }
        const params = new URLSearchParams({
          grant_type: "authorization_code",
          [config.clientIdParamName]: config.appId,
          code,
          redirect_uri: pending.redirectUri
        });
        if (config.pkceEnabled) {
          params.set("code_verifier", pending.codeVerifier);
        }
        if (config.clientSecret) {
          params.set(config.clientSecretParamName, config.clientSecret);
        }
        if (config.additionalTokenParameters) {
          for (const [k, v] of Object.entries(config.additionalTokenParameters)) {
            params.set(k, v);
          }
        }
        if (config.logsEnabled) {
          console.log(`[OAuth2:${providerId}] Exchanging code at:`, config.accessTokenEndpoint);
        }
        const response = await fetch(config.accessTokenEndpoint, {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded"
          },
          body: params.toString()
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`OAuth2 token exchange failed (${response.status}): ${text}`);
        }
        return await response.json();
      }
      async refreshWithRefreshToken(providerId, refreshToken, additionalParameters) {
        const config = this.getProvider(providerId);
        if (!config.accessTokenEndpoint) {
          throw new Error(`No accessTokenEndpoint configured for provider '${providerId}'.`);
        }
        const params = new URLSearchParams({
          grant_type: "refresh_token",
          refresh_token: refreshToken,
          [config.clientIdParamName]: config.appId
        });
        if (config.clientSecret) {
          params.set(config.clientSecretParamName, config.clientSecret);
        }
        if (config.additionalTokenParameters) {
          for (const [k, v] of Object.entries(config.additionalTokenParameters)) {
            params.set(k, v);
          }
        }
        if (additionalParameters) {
          for (const [k, v] of Object.entries(additionalParameters)) {
            params.set(k, v);
          }
        }
        const response = await fetch(config.accessTokenEndpoint, {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded"
          },
          body: params.toString()
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`OAuth2 refresh failed (${response.status}): ${text}`);
        }
        return await response.json();
      }
      async fetchResource(providerId, accessToken) {
        const config = this.getProvider(providerId);
        if (!config.resourceUrl) {
          throw new Error(`No resourceUrl configured for provider '${providerId}'.`);
        }
        const headers = {
          Authorization: `Bearer ${accessToken}`
        };
        if (config.additionalResourceHeaders) {
          Object.assign(headers, config.additionalResourceHeaders);
        }
        const response = await fetch(config.resourceUrl, {
          headers
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`Unable to fetch OAuth2 resource (${response.status}): ${text}`);
        }
        return await response.json();
      }
      persistTokens(providerId, tokens) {
        localStorage.setItem(this.getTokensKey(providerId), JSON.stringify(tokens));
      }
      getStoredTokens(providerId) {
        const raw = localStorage.getItem(this.getTokensKey(providerId));
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn(`Failed to parse stored OAuth2 tokens for provider '${providerId}'`, err);
          return null;
        }
      }
      persistPendingLogin(state, payload) {
        localStorage.setItem(`${this.STATE_PREFIX}${state}`, JSON.stringify(payload));
      }
      consumePendingLogin(state) {
        const key = `${this.STATE_PREFIX}${state}`;
        const raw = localStorage.getItem(key);
        localStorage.removeItem(key);
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn("Failed to parse pending OAuth2 login payload", err);
          return null;
        }
      }
      generateState() {
        return [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
      }
      generateCodeVerifier() {
        const array = new Uint8Array(64);
        crypto.getRandomValues(array);
        return Array.from(array).map((b) => "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"[b % 66]).join("");
      }
      async generateCodeChallenge(codeVerifier) {
        const encoder = new TextEncoder();
        const data = encoder.encode(codeVerifier);
        const digest = await crypto.subtle.digest("SHA-256", data);
        return this.base64UrlEncode(new Uint8Array(digest));
      }
      base64UrlEncode(buffer) {
        let binary = "";
        buffer.forEach((b) => binary += String.fromCharCode(b));
        return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
      }
      decodeIdToken(idToken) {
        const parts = idToken.split(".");
        if (parts.length < 2) {
          throw new Error("Invalid JWT: missing parts");
        }
        const payload = parts[1];
        const normalized = payload.replace(/-/g, "+").replace(/_/g, "/");
        const padded = normalized + "=".repeat((4 - normalized.length % 4) % 4);
        const json = atob(padded);
        return JSON.parse(json);
      }
      getAccessTokenExpirationDate(providerId) {
        const tokens = this.getStoredTokens(providerId);
        if (!(tokens === null || tokens === void 0 ? void 0 : tokens.expiresAt))
          return { expirationDate: null };
        return { expirationDate: new Date(tokens.expiresAt).toISOString() };
      }
      isAccessTokenAvailable(providerId) {
        const tokens = this.getStoredTokens(providerId);
        return { isAvailable: !!(tokens === null || tokens === void 0 ? void 0 : tokens.accessToken) };
      }
      isAccessTokenExpired(providerId) {
        const tokens = this.getStoredTokens(providerId);
        if (!(tokens === null || tokens === void 0 ? void 0 : tokens.expiresAt))
          return { isExpired: true };
        return { isExpired: tokens.expiresAt <= Date.now() };
      }
      isRefreshTokenAvailable(providerId) {
        const tokens = this.getStoredTokens(providerId);
        return { isAvailable: !!(tokens === null || tokens === void 0 ? void 0 : tokens.refreshToken) };
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/telegram-provider.js
var TelegramSocialLogin;
var init_telegram_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/telegram-provider.js"() {
    init_tslib_es6();
    init_base();
    init_errors();
    init_oauth_popup_bridge();
    TelegramSocialLogin = class extends BaseSocialLogin {
      constructor() {
        super(...arguments);
        this.botId = null;
        this.redirectUrl = null;
        this.origin = null;
        this.requestAccess = "write";
        this.languageCode = null;
        this.TOKENS_KEY = "capgo_social_login_telegram_session_v1";
        this.STATE_PREFIX = "capgo_social_login_telegram_state_";
        this.SESSION_TTL_MS = 24 * 60 * 60 * 1e3;
      }
      initialize(botId, requestAccess, redirectUrl, origin, languageCode) {
        this.botId = botId;
        this.requestAccess = requestAccess !== null && requestAccess !== void 0 ? requestAccess : "write";
        this.redirectUrl = redirectUrl !== null && redirectUrl !== void 0 ? redirectUrl : null;
        this.origin = origin !== null && origin !== void 0 ? origin : null;
        this.languageCode = languageCode !== null && languageCode !== void 0 ? languageCode : null;
      }
      async login(options) {
        var _a, _b, _c, _d, _e;
        if (!this.botId) {
          throw new Error("Telegram botId is not configured. Call initialize() first.");
        }
        const redirectUri = (_b = (_a = options.redirectUrl) !== null && _a !== void 0 ? _a : this.redirectUrl) !== null && _b !== void 0 ? _b : window.location.origin + window.location.pathname;
        const state = (_c = options.state) !== null && _c !== void 0 ? _c : this.generateState();
        const requestAccess = (_d = options.requestAccess) !== null && _d !== void 0 ? _d : this.requestAccess;
        const origin = (_e = this.origin) !== null && _e !== void 0 ? _e : this.getOriginFromRedirect(redirectUri);
        if (!this.isHttpOrigin(origin)) {
          throw new Error("Telegram origin must be a valid http(s) URL registered with BotFather. Pass origin when redirectUrl is not http(s).");
        }
        const returnTo = this.appendStateToRedirect(redirectUri, state);
        this.persistPendingLogin(state, {
          redirectUri,
          requestAccess
        });
        localStorage.setItem(BaseSocialLogin.OAUTH_STATE_KEY, JSON.stringify({ provider: "telegram", state }));
        const authUrl = this.buildAuthUrl(origin, requestAccess, returnTo);
        const popup = this.openPopup(authUrl);
        return new Promise((resolve, reject) => {
          if (!popup) {
            this.clearPendingTelegramState(state);
            reject(new Error("Unable to open login window. Please allow popups."));
            return;
          }
          let settled = false;
          let timeoutHandle = 0;
          let popupClosedInterval = 0;
          let removeOAuthListener = null;
          const cleanup = (shouldClose = false) => {
            clearTimeout(timeoutHandle);
            clearInterval(popupClosedInterval);
            if (removeOAuthListener) {
              removeOAuthListener();
              removeOAuthListener = null;
            }
            this.clearPendingTelegramState(state);
            if (shouldClose) {
              try {
                popup.close();
              } catch (_a2) {
              }
            }
          };
          const settle = (shouldClose, action) => {
            if (settled)
              return;
            settled = true;
            cleanup(shouldClose);
            action();
          };
          removeOAuthListener = listenForOAuthResult("telegram", state, {
            onResponse: (data) => {
              if ((data === null || data === void 0 ? void 0 : data.provider) && data.provider !== "telegram") {
                return;
              }
              const _a2 = data, { provider: _ignoredProvider, type: _ignoredType, _ts: _ignoredTs } = _a2, payload = __rest(_a2, ["provider", "type", "_ts"]);
              settle(true, () => {
                resolve({
                  provider: "telegram",
                  result: payload
                });
              });
            },
            onError: (error, code) => {
              const message = error || "Telegram login was cancelled.";
              settle(true, () => {
                reject(code === "USER_CANCELLED" ? createUserCancelledError(message) : inferUserCancelledError(message));
              });
            }
          });
          timeoutHandle = window.setTimeout(() => {
            settle(true, () => {
              reject(new Error("Telegram login timed out."));
            });
          }, 3e5);
          popupClosedInterval = window.setInterval(() => {
            try {
              if (popup.closed) {
                settle(false, () => {
                  reject(createUserCancelledError("Telegram login window was closed."));
                });
              }
            } catch (_a2) {
              clearInterval(popupClosedInterval);
            }
          }, 1e3);
        });
      }
      async logout() {
        localStorage.removeItem(this.TOKENS_KEY);
      }
      async isLoggedIn() {
        const session = this.getStoredSession();
        if (!session) {
          return { isLoggedIn: false };
        }
        const isValid = session.expiresAt > Date.now();
        if (!isValid) {
          localStorage.removeItem(this.TOKENS_KEY);
        }
        return { isLoggedIn: isValid };
      }
      async getAuthorizationCode() {
        throw new Error("getAuthorizationCode is not available for Telegram.");
      }
      async refresh() {
        throw new Error("Telegram refresh is not supported. Call login() again.");
      }
      async handleOAuthRedirect(url, expectedState) {
        var _a;
        const params = url.searchParams;
        const stateFromUrl = params.get("state");
        if (!stateFromUrl) {
          return null;
        }
        if (expectedState && expectedState !== stateFromUrl) {
          return { error: "Telegram login session expired or state mismatch." };
        }
        const pending = this.consumePendingLogin(stateFromUrl);
        if (!pending) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "Telegram login session expired or state mismatch." };
        }
        const error = params.get("error");
        if (error) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: params.get("error_description") || error };
        }
        const id = params.get("id");
        const authDateRaw = params.get("auth_date");
        const hash = params.get("hash");
        if (!id || !authDateRaw || !hash) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "Telegram login payload is incomplete." };
        }
        const profile = {
          id,
          firstName: (_a = params.get("first_name")) !== null && _a !== void 0 ? _a : "",
          lastName: params.get("last_name"),
          username: params.get("username"),
          photoUrl: params.get("photo_url")
        };
        const authDate = Number(authDateRaw);
        if (!Number.isInteger(authDate)) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "Telegram auth_date is invalid." };
        }
        const result = {
          profile,
          authDate,
          hash,
          requestAccess: pending.requestAccess
        };
        this.persistSession({
          expiresAt: authDate * 1e3 + this.SESSION_TTL_MS
        });
        localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
        return {
          provider: "telegram",
          result
        };
      }
      buildAuthUrl(origin, requestAccess, returnTo) {
        var _a;
        const params = new URLSearchParams({
          bot_id: (_a = this.botId) !== null && _a !== void 0 ? _a : "",
          origin,
          request_access: requestAccess,
          return_to: returnTo,
          embed: "1",
          mobile: "1"
        });
        if (this.languageCode) {
          params.set("lang", this.languageCode);
        }
        return `https://oauth.telegram.org/auth?${params.toString()}`;
      }
      openPopup(authUrl) {
        const width = 500;
        const height = 650;
        const left = window.screenX + (window.outerWidth - width) / 2;
        const top = window.screenY + (window.outerHeight - height) / 2;
        return window.open(authUrl, "TelegramLogin", `width=${width},height=${height},left=${left},top=${top},popup=1`);
      }
      appendStateToRedirect(redirectUri, state) {
        try {
          const redirect = new URL(redirectUri);
          redirect.searchParams.set("state", state);
          return redirect.toString();
        } catch (_a) {
          return redirectUri;
        }
      }
      isHttpOrigin(value) {
        if (!value) {
          return false;
        }
        try {
          const url = new URL(value);
          return url.protocol === "http:" || url.protocol === "https:";
        } catch (_a) {
          return false;
        }
      }
      getOriginFromRedirect(redirectUri) {
        return this.isHttpOrigin(redirectUri) ? new URL(redirectUri).origin : void 0;
      }
      persistSession(session) {
        localStorage.setItem(this.TOKENS_KEY, JSON.stringify(session));
      }
      getStoredSession() {
        const raw = localStorage.getItem(this.TOKENS_KEY);
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn("Failed to parse stored Telegram session", err);
          return null;
        }
      }
      persistPendingLogin(state, payload) {
        localStorage.setItem(`${this.STATE_PREFIX}${state}`, JSON.stringify(payload));
      }
      consumePendingLogin(state) {
        const key = `${this.STATE_PREFIX}${state}`;
        const raw = localStorage.getItem(key);
        localStorage.removeItem(key);
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn("Failed to parse pending Telegram login payload", err);
          return null;
        }
      }
      clearPendingTelegramState(state) {
        try {
          localStorage.removeItem(`${this.STATE_PREFIX}${state}`);
          const raw = localStorage.getItem(BaseSocialLogin.OAUTH_STATE_KEY);
          if (!raw) {
            return;
          }
          const parsed = JSON.parse(raw);
          if (parsed.provider === "telegram" && parsed.state === state) {
            localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          }
        } catch (_a) {
        }
      }
      generateState() {
        return [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/twitter-provider.js
var TwitterSocialLogin;
var init_twitter_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/twitter-provider.js"() {
    init_tslib_es6();
    init_base();
    init_errors();
    TwitterSocialLogin = class extends BaseSocialLogin {
      constructor() {
        super(...arguments);
        this.clientId = null;
        this.redirectUrl = null;
        this.defaultScopes = ["tweet.read", "users.read"];
        this.forceLogin = false;
        this.TOKENS_KEY = "capgo_social_login_twitter_tokens_v1";
        this.STATE_PREFIX = "capgo_social_login_twitter_state_";
      }
      async initialize(clientId, redirectUrl, defaultScopes, forceLogin, audience) {
        this.clientId = clientId;
        this.redirectUrl = redirectUrl !== null && redirectUrl !== void 0 ? redirectUrl : null;
        if (defaultScopes === null || defaultScopes === void 0 ? void 0 : defaultScopes.length) {
          this.defaultScopes = defaultScopes;
        }
        this.forceLogin = forceLogin !== null && forceLogin !== void 0 ? forceLogin : false;
        this.audience = audience !== null && audience !== void 0 ? audience : void 0;
      }
      async login(options) {
        var _a, _b, _c, _d, _e, _f;
        if (!this.clientId) {
          throw new Error("Twitter Client ID not configured. Call initialize() first.");
        }
        const redirectUri = (_b = (_a = options.redirectUrl) !== null && _a !== void 0 ? _a : this.redirectUrl) !== null && _b !== void 0 ? _b : window.location.origin + window.location.pathname;
        const scopes = ((_c = options.scopes) === null || _c === void 0 ? void 0 : _c.length) ? options.scopes : this.defaultScopes;
        const state = (_d = options.state) !== null && _d !== void 0 ? _d : this.generateState();
        const codeVerifier = (_e = options.codeVerifier) !== null && _e !== void 0 ? _e : this.generateCodeVerifier();
        const codeChallenge = await this.generateCodeChallenge(codeVerifier);
        this.persistPendingLogin(state, {
          clientId: this.clientId,
          codeVerifier,
          redirectUri,
          scopes
        });
        localStorage.setItem(BaseSocialLogin.OAUTH_STATE_KEY, JSON.stringify({ provider: "twitter", state }));
        const params = new URLSearchParams({
          response_type: "code",
          client_id: this.clientId,
          redirect_uri: redirectUri,
          scope: scopes.join(" "),
          state,
          code_challenge: codeChallenge,
          code_challenge_method: "S256"
        });
        if (((_f = options.forceLogin) !== null && _f !== void 0 ? _f : this.forceLogin) === true) {
          params.set("force_login", "true");
        }
        if (this.audience) {
          params.set("audience", this.audience);
        }
        const authUrl = `https://x.com/i/oauth2/authorize?${params.toString()}`;
        const width = 500;
        const height = 650;
        const left = window.screenX + (window.outerWidth - width) / 2;
        const top = window.screenY + (window.outerHeight - height) / 2;
        const popup = window.open(authUrl, "XLogin", `width=${width},height=${height},left=${left},top=${top},popup=1`);
        return new Promise((resolve, reject) => {
          if (!popup) {
            reject(new Error("Unable to open login window. Please allow popups."));
            return;
          }
          const channelName = `twitter_oauth_${state}`;
          let broadcastChannel = null;
          try {
            broadcastChannel = new BroadcastChannel(channelName);
          } catch (_a2) {
          }
          const cleanup = (messageHandler2, timeoutHandle2, intervalHandle) => {
            window.removeEventListener("message", messageHandler2);
            clearTimeout(timeoutHandle2);
            clearInterval(intervalHandle);
            if (broadcastChannel) {
              broadcastChannel.close();
            }
          };
          const handleOAuthMessage = (data) => {
            if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-response") {
              if ((data === null || data === void 0 ? void 0 : data.provider) && data.provider !== "twitter") {
                return false;
              }
              cleanup(messageHandler, timeoutHandle, popupClosedInterval);
              const _a2 = data, { provider: _ignoredProvider, type: _ignoredType } = _a2, payload = __rest(_a2, ["provider", "type"]);
              resolve({
                provider: "twitter",
                result: payload
              });
              return true;
            } else if ((data === null || data === void 0 ? void 0 : data.type) === "oauth-error") {
              if ((data === null || data === void 0 ? void 0 : data.provider) && data.provider !== "twitter") {
                return false;
              }
              cleanup(messageHandler, timeoutHandle, popupClosedInterval);
              reject(inferUserCancelledError(data.error || "Twitter login was cancelled."));
              return true;
            }
            return false;
          };
          if (broadcastChannel) {
            broadcastChannel.onmessage = (event) => {
              handleOAuthMessage(event.data);
            };
          }
          const messageHandler = (event) => {
            if (event.origin !== window.location.origin) {
              return;
            }
            handleOAuthMessage(event.data);
          };
          window.addEventListener("message", messageHandler);
          const timeoutHandle = window.setTimeout(() => {
            cleanup(messageHandler, timeoutHandle, popupClosedInterval);
            try {
              popup.close();
            } catch (_a2) {
            }
            reject(new Error("Twitter login timed out."));
          }, 3e5);
          const popupClosedInterval = window.setInterval(() => {
            try {
              if (popup.closed) {
                cleanup(messageHandler, timeoutHandle, popupClosedInterval);
                reject(createUserCancelledError("Twitter login window was closed."));
              }
            } catch (_a2) {
              clearInterval(popupClosedInterval);
            }
          }, 1e3);
        });
      }
      async logout() {
        localStorage.removeItem(this.TOKENS_KEY);
      }
      async isLoggedIn() {
        const tokens = this.getStoredTokens();
        if (!tokens) {
          return { isLoggedIn: false };
        }
        const isValid = tokens.expiresAt > Date.now();
        if (!isValid) {
          localStorage.removeItem(this.TOKENS_KEY);
        }
        return { isLoggedIn: isValid };
      }
      async getAuthorizationCode() {
        const tokens = this.getStoredTokens();
        if (!tokens) {
          throw new Error("Twitter access token is not available.");
        }
        return {
          accessToken: tokens.accessToken
        };
      }
      async refresh() {
        const tokens = this.getStoredTokens();
        if (!(tokens === null || tokens === void 0 ? void 0 : tokens.refreshToken)) {
          throw new Error("No Twitter refresh token is available. Include offline.access scope to receive one.");
        }
        await this.refreshWithRefreshToken(tokens.refreshToken);
      }
      async handleOAuthRedirect(url, expectedState) {
        const params = url.searchParams;
        const stateFromUrl = expectedState !== null && expectedState !== void 0 ? expectedState : params.get("state");
        if (!stateFromUrl) {
          return null;
        }
        const pending = this.consumePendingLogin(stateFromUrl);
        if (!pending) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "Twitter login session expired or state mismatch." };
        }
        const error = params.get("error");
        if (error) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: params.get("error_description") || error };
        }
        const code = params.get("code");
        if (!code) {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
          return { error: "Twitter authorization code missing from redirect." };
        }
        try {
          const tokens = await this.exchangeAuthorizationCode(code, pending);
          const profile = await this.fetchProfile(tokens.access_token);
          const expiresAt = Date.now() + tokens.expires_in * 1e3;
          const scopeArray = tokens.scope.split(" ").filter(Boolean);
          this.persistTokens({
            accessToken: tokens.access_token,
            refreshToken: tokens.refresh_token,
            expiresAt,
            scope: scopeArray,
            tokenType: tokens.token_type,
            userId: profile.id,
            profile
          });
          return {
            provider: "twitter",
            result: {
              accessToken: {
                token: tokens.access_token,
                tokenType: tokens.token_type,
                expires: new Date(expiresAt).toISOString(),
                userId: profile.id
              },
              refreshToken: tokens.refresh_token,
              scope: scopeArray,
              tokenType: tokens.token_type,
              expiresIn: tokens.expires_in,
              profile
            }
          };
        } catch (err) {
          if (err instanceof Error) {
            return { error: err.message };
          }
          return { error: "Twitter login failed unexpectedly." };
        } finally {
          localStorage.removeItem(BaseSocialLogin.OAUTH_STATE_KEY);
        }
      }
      async exchangeAuthorizationCode(code, pending) {
        const params = new URLSearchParams({
          grant_type: "authorization_code",
          client_id: pending.clientId,
          code,
          redirect_uri: pending.redirectUri,
          code_verifier: pending.codeVerifier
        });
        const response = await fetch("https://api.x.com/2/oauth2/token", {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded"
          },
          body: params.toString()
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`Twitter token exchange failed (${response.status}): ${text}`);
        }
        return await response.json();
      }
      async refreshWithRefreshToken(refreshToken) {
        var _a, _b;
        const params = new URLSearchParams({
          grant_type: "refresh_token",
          refresh_token: refreshToken,
          client_id: (_a = this.clientId) !== null && _a !== void 0 ? _a : ""
        });
        const response = await fetch("https://api.x.com/2/oauth2/token", {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded"
          },
          body: params.toString()
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`Twitter refresh failed (${response.status}): ${text}`);
        }
        const tokens = await response.json();
        const profile = await this.fetchProfile(tokens.access_token);
        const expiresAt = Date.now() + tokens.expires_in * 1e3;
        const scopeArray = tokens.scope.split(" ").filter(Boolean);
        this.persistTokens({
          accessToken: tokens.access_token,
          refreshToken: (_b = tokens.refresh_token) !== null && _b !== void 0 ? _b : refreshToken,
          expiresAt,
          scope: scopeArray,
          tokenType: tokens.token_type,
          userId: profile.id,
          profile
        });
      }
      async fetchProfile(accessToken) {
        var _a, _b, _c, _d;
        const fields = ["profile_image_url", "verified", "name", "username"];
        const response = await fetch(`https://api.x.com/2/users/me?user.fields=${fields.join(",")}`, {
          headers: {
            Authorization: `Bearer ${accessToken}`
          }
        });
        if (!response.ok) {
          const text = await response.text();
          throw new Error(`Unable to fetch Twitter profile (${response.status}): ${text}`);
        }
        const payload = await response.json();
        if (!payload.data) {
          throw new Error("Twitter profile payload is missing data.");
        }
        return {
          id: payload.data.id,
          username: payload.data.username,
          name: (_a = payload.data.name) !== null && _a !== void 0 ? _a : null,
          profileImageUrl: (_b = payload.data.profile_image_url) !== null && _b !== void 0 ? _b : null,
          verified: (_c = payload.data.verified) !== null && _c !== void 0 ? _c : false,
          email: (_d = payload.data.email) !== null && _d !== void 0 ? _d : null
        };
      }
      persistTokens(tokens) {
        localStorage.setItem(this.TOKENS_KEY, JSON.stringify(tokens));
      }
      getStoredTokens() {
        const raw = localStorage.getItem(this.TOKENS_KEY);
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn("Failed to parse stored Twitter tokens", err);
          return null;
        }
      }
      persistPendingLogin(state, payload) {
        localStorage.setItem(`${this.STATE_PREFIX}${state}`, JSON.stringify(payload));
      }
      consumePendingLogin(state) {
        const key = `${this.STATE_PREFIX}${state}`;
        const raw = localStorage.getItem(key);
        localStorage.removeItem(key);
        if (!raw) {
          return null;
        }
        try {
          return JSON.parse(raw);
        } catch (err) {
          console.warn("Failed to parse pending Twitter login payload", err);
          return null;
        }
      }
      generateState() {
        return [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
      }
      generateCodeVerifier() {
        const array = new Uint8Array(64);
        crypto.getRandomValues(array);
        return Array.from(array).map((b) => "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"[b % 66]).join("");
      }
      async generateCodeChallenge(codeVerifier) {
        const encoder = new TextEncoder();
        const data = encoder.encode(codeVerifier);
        const digest = await crypto.subtle.digest("SHA-256", data);
        return this.base64UrlEncode(new Uint8Array(digest));
      }
      base64UrlEncode(buffer) {
        let binary = "";
        buffer.forEach((b) => binary += String.fromCharCode(b));
        return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/linkedin-provider.js
var LINKEDIN_PROVIDER_ID, LINKEDIN_REDIRECT_PENDING_KEY, LINKEDIN_AUTH_URL, LINKEDIN_TOKEN_URL, LINKEDIN_RESOURCE_URL, LINKEDIN_DEFAULT_SCOPE, normalizeScope, buildLinkedInOAuthConfig, createOAuthState, buildLinkedInLoginOptions, isLinkedInOAuthResult, asLinkedInLoginResult, markLinkedInRedirectPending, consumeLinkedInRedirectPending;
var init_linkedin_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/linkedin-provider.js"() {
    LINKEDIN_PROVIDER_ID = "linkedin";
    LINKEDIN_REDIRECT_PENDING_KEY = "capgo_social_login_linkedin_redirect";
    LINKEDIN_AUTH_URL = "https://www.linkedin.com/oauth/v2/authorization";
    LINKEDIN_TOKEN_URL = "https://www.linkedin.com/oauth/v2/accessToken";
    LINKEDIN_RESOURCE_URL = "https://api.linkedin.com/v2/userinfo";
    LINKEDIN_DEFAULT_SCOPE = "openid profile email";
    normalizeScope = (scope) => {
      if (!scope)
        return LINKEDIN_DEFAULT_SCOPE;
      if (Array.isArray(scope)) {
        return scope.filter(Boolean).join(" ");
      }
      return scope;
    };
    buildLinkedInOAuthConfig = (config) => {
      var _a, _b, _c, _d, _e, _f, _g, _h, _j;
      const scope = normalizeScope((_a = config.scope) !== null && _a !== void 0 ? _a : config.scopes);
      return Object.assign(Object.assign({}, config), { appId: (_b = config.appId) !== null && _b !== void 0 ? _b : config.clientId, clientSecret: config.clientSecret, authorizationBaseUrl: (_d = (_c = config.authorizationBaseUrl) !== null && _c !== void 0 ? _c : config.authorizationEndpoint) !== null && _d !== void 0 ? _d : LINKEDIN_AUTH_URL, accessTokenEndpoint: (_f = (_e = config.accessTokenEndpoint) !== null && _e !== void 0 ? _e : config.tokenEndpoint) !== null && _f !== void 0 ? _f : LINKEDIN_TOKEN_URL, resourceUrl: (_g = config.resourceUrl) !== null && _g !== void 0 ? _g : LINKEDIN_RESOURCE_URL, responseType: (_h = config.responseType) !== null && _h !== void 0 ? _h : "code", pkceEnabled: (_j = config.pkceEnabled) !== null && _j !== void 0 ? _j : true, scope });
    };
    createOAuthState = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");
    buildLinkedInLoginOptions = (options = {}) => {
      var _a;
      const scope = (_a = options.scope) !== null && _a !== void 0 ? _a : options.scopes;
      const loginOptions = Object.assign(Object.assign(Object.assign({}, options), { providerId: LINKEDIN_PROVIDER_ID }), scope === void 0 ? {} : { scope });
      if (loginOptions.flow === "redirect" && !loginOptions.state) {
        loginOptions.state = createOAuthState();
      }
      return loginOptions;
    };
    isLinkedInOAuthResult = (result) => result.provider === "oauth2" && result.result.providerId === LINKEDIN_PROVIDER_ID;
    asLinkedInLoginResult = (result) => ({
      provider: "linkedin",
      result: result.result
    });
    markLinkedInRedirectPending = (state) => {
      try {
        sessionStorage.setItem(LINKEDIN_REDIRECT_PENDING_KEY, state);
      } catch (_a) {
      }
    };
    consumeLinkedInRedirectPending = (state) => {
      try {
        const pending = sessionStorage.getItem(LINKEDIN_REDIRECT_PENDING_KEY);
        sessionStorage.removeItem(LINKEDIN_REDIRECT_PENDING_KEY);
        return Boolean(pending && state && pending === state);
      } catch (_a) {
        return false;
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/tiktok-provider.js
var TIKTOK_PROVIDER_ID, TIKTOK_AUTH_URL, TIKTOK_TOKEN_URL, TIKTOK_DEFAULT_SCOPE, serializeTikTokScope, buildTikTokOAuthConfig, buildTikTokLoginOptions, isTikTokOAuthResult, asTikTokLoginResult;
var init_tiktok_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/tiktok-provider.js"() {
    TIKTOK_PROVIDER_ID = "tiktok";
    TIKTOK_AUTH_URL = "https://www.tiktok.com/v2/auth/authorize/";
    TIKTOK_TOKEN_URL = "https://open.tiktokapis.com/v2/oauth/token/";
    TIKTOK_DEFAULT_SCOPE = "user.info.basic";
    serializeTikTokScope = (scope) => {
      if (scope === void 0 || scope === null || scope === "") {
        return void 0;
      }
      if (Array.isArray(scope)) {
        return scope.filter(Boolean).join(",");
      }
      return scope;
    };
    buildTikTokOAuthConfig = (config) => {
      var _a, _b, _c, _d;
      return {
        appId: config.clientKey,
        clientSecret: config.clientSecret,
        authorizationBaseUrl: TIKTOK_AUTH_URL,
        accessTokenEndpoint: TIKTOK_TOKEN_URL,
        redirectUrl: config.redirectUrl,
        responseType: "code",
        pkceEnabled: (_a = config.pkceEnabled) !== null && _a !== void 0 ? _a : true,
        scope: (_c = serializeTikTokScope((_b = config.scope) !== null && _b !== void 0 ? _b : config.scopes)) !== null && _c !== void 0 ? _c : TIKTOK_DEFAULT_SCOPE,
        clientIdParamName: "client_key",
        clientSecretParamName: "client_secret",
        logsEnabled: (_d = config.logsEnabled) !== null && _d !== void 0 ? _d : false
      };
    };
    buildTikTokLoginOptions = (options = {}) => {
      var _a;
      const scope = serializeTikTokScope((_a = options.scope) !== null && _a !== void 0 ? _a : options.scopes);
      return Object.assign(Object.assign({ providerId: TIKTOK_PROVIDER_ID }, scope === void 0 ? {} : { scope }), { state: options.state, codeVerifier: options.codeVerifier, redirectUrl: options.redirectUrl });
    };
    isTikTokOAuthResult = (result) => result.provider === "oauth2" && result.result.providerId === TIKTOK_PROVIDER_ID;
    asTikTokLoginResult = (result) => ({
      provider: "tiktok",
      result: result.result
    });
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/apple-provider.js
var AppleSocialLogin;
var init_apple_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/apple-provider.js"() {
    init_base();
    init_errors();
    AppleSocialLogin = class extends BaseSocialLogin {
      constructor() {
        super(...arguments);
        this.clientId = null;
        this.redirectUrl = null;
        this.scriptLoaded = false;
        this.scriptUrl = "https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/en_US/appleid.auth.js";
        this.useProperTokenExchange = false;
      }
      async initialize(clientId, redirectUrl, useProperTokenExchange = false) {
        this.clientId = clientId;
        this.redirectUrl = redirectUrl || null;
        this.useProperTokenExchange = useProperTokenExchange;
        if (clientId) {
          await this.loadAppleScript();
        }
      }
      async login(options) {
        if (!this.clientId) {
          throw new Error("Apple Client ID not set. Call initialize() first.");
        }
        if (!this.scriptLoaded) {
          throw new Error("Apple Sign-In script not loaded.");
        }
        return new Promise((resolve, reject) => {
          var _a, _b;
          AppleID.auth.init({
            clientId: (_a = this.clientId) !== null && _a !== void 0 ? _a : "",
            scope: ((_b = options.scopes) === null || _b === void 0 ? void 0 : _b.join(" ")) || "name email",
            redirectURI: this.redirectUrl || window.location.href,
            state: options.state,
            nonce: options.nonce,
            usePopup: true
          });
          AppleID.auth.signIn().then((res) => {
            var _a2, _b2, _c, _d, _e;
            let accessToken;
            if (this.useProperTokenExchange) {
              accessToken = null;
            } else {
              accessToken = {
                token: res.authorization.code || ""
              };
            }
            const result = Object.assign({ profile: {
              user: res.user || "",
              email: ((_a2 = res.user) === null || _a2 === void 0 ? void 0 : _a2.email) || null,
              givenName: ((_c = (_b2 = res.user) === null || _b2 === void 0 ? void 0 : _b2.name) === null || _c === void 0 ? void 0 : _c.firstName) || null,
              familyName: ((_e = (_d = res.user) === null || _d === void 0 ? void 0 : _d.name) === null || _e === void 0 ? void 0 : _e.lastName) || null
            }, accessToken, idToken: res.authorization.id_token || null }, this.useProperTokenExchange && { authorizationCode: res.authorization.code });
            resolve({ provider: "apple", result });
          }).catch((error) => {
            var _a2, _b2, _c;
            const message = (_c = (_b2 = (_a2 = error === null || error === void 0 ? void 0 : error.message) !== null && _a2 !== void 0 ? _a2 : error === null || error === void 0 ? void 0 : error.localizedDescription) !== null && _b2 !== void 0 ? _b2 : error === null || error === void 0 ? void 0 : error.error) !== null && _c !== void 0 ? _c : "Apple login failed";
            reject(inferUserCancelledError(message));
          });
        });
      }
      async logout() {
        console.log("Apple logout: Session should be managed on the client side");
      }
      async isLoggedIn() {
        console.log("Apple login status should be managed on the client side");
        return { isLoggedIn: false };
      }
      async getAuthorizationCode() {
        console.log("Apple authorization code should be stored during login");
        throw new Error("Apple authorization code not available");
      }
      async refresh() {
        console.log("Apple refresh not available on web");
      }
      async loadAppleScript() {
        if (this.scriptLoaded)
          return;
        return this.loadScript(this.scriptUrl).then(() => {
          this.scriptLoaded = true;
        });
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/facebook-provider.js
var FacebookSocialLogin;
var init_facebook_provider = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/facebook-provider.js"() {
    init_base();
    init_errors();
    FacebookSocialLogin = class extends BaseSocialLogin {
      constructor() {
        super(...arguments);
        this.appId = null;
        this.scriptLoaded = false;
        this.locale = "en_US";
      }
      async initialize(appId, locale) {
        this.appId = appId;
        if (locale) {
          this.locale = locale;
        }
        if (appId) {
          await this.loadFacebookScript(this.locale);
          FB.init({
            appId: this.appId,
            version: "v17.0",
            xfbml: true,
            cookie: true
          });
        }
      }
      async login(options) {
        if (!this.appId) {
          throw new Error("Facebook App ID not set. Call initialize() first.");
        }
        return new Promise((resolve, reject) => {
          var _a;
          let settled = false;
          let waitingForStatus = false;
          const resolveWithProfile = (authResponse) => {
            if (settled)
              return;
            if (!(authResponse === null || authResponse === void 0 ? void 0 : authResponse.accessToken) || !authResponse.userID) {
              settled = true;
              reject(new Error("Facebook login failed"));
              return;
            }
            const accessToken = authResponse.accessToken;
            const userId = authResponse.userID;
            FB.api("/me", { fields: "id,name,email,picture" }, (userInfo) => {
              var _a2, _b;
              settled = true;
              const result = {
                accessToken: {
                  token: accessToken,
                  userId
                },
                profile: {
                  userID: userInfo.id,
                  name: userInfo.name,
                  email: userInfo.email || null,
                  imageURL: ((_b = (_a2 = userInfo.picture) === null || _a2 === void 0 ? void 0 : _a2.data) === null || _b === void 0 ? void 0 : _b.url) || null,
                  friendIDs: [],
                  birthday: null,
                  ageRange: null,
                  gender: null,
                  location: null,
                  hometown: null,
                  profileURL: null
                },
                idToken: null
              };
              resolve({ provider: "facebook", result });
            });
          };
          const waitForConnected = () => {
            if (settled || waitingForStatus)
              return;
            waitingForStatus = true;
            this.waitForConnection().then((statusResponse) => resolveWithProfile(statusResponse.authResponse)).catch((error) => {
              if (settled)
                return;
              settled = true;
              reject(error);
            });
          };
          FB.login((response) => {
            if (response.status === "connected") {
              resolveWithProfile(response.authResponse);
            } else if (response.status === "not_authorized" || response.status === "unknown") {
              reject(createUserCancelledError("Facebook login was cancelled."));
            } else {
              waitForConnected();
            }
          }, ((_a = options.permissions) === null || _a === void 0 ? void 0 : _a.length) ? { scope: options.permissions.join(",") } : void 0);
        });
      }
      async logout() {
        return new Promise((resolve) => {
          FB.logout(() => resolve());
        });
      }
      async isLoggedIn() {
        return new Promise((resolve) => {
          FB.getLoginStatus((response) => {
            resolve({ isLoggedIn: response.status === "connected" });
          });
        });
      }
      async getAuthorizationCode() {
        return new Promise((resolve, reject) => {
          FB.getLoginStatus((response) => {
            var _a;
            if (response.status === "connected") {
              resolve({ accessToken: ((_a = response.authResponse) === null || _a === void 0 ? void 0 : _a.accessToken) || "" });
            } else {
              reject(new Error("No Facebook authorization code available"));
            }
          });
        });
      }
      async refresh(options) {
        await this.login(options);
      }
      async getProfile(fields) {
        if (!this.appId) {
          throw new Error("Facebook App ID not set. Call initialize() first.");
        }
        const requestedFields = Array.isArray(fields) && fields.length > 0 ? fields : ["id", "name", "email", "picture"];
        return new Promise((resolve, reject) => {
          FB.getLoginStatus((statusResponse) => {
            if (statusResponse.status !== "connected") {
              reject(new Error("User is not logged in. Call login() before fetching profile."));
              return;
            }
            FB.api("/me", { fields: requestedFields.join(",") }, (profile) => {
              var _a, _b, _c, _d, _e, _f, _g;
              if (profile && !profile.error) {
                resolve({
                  profile: Object.assign(Object.assign({}, profile), { id: (_a = profile.id) !== null && _a !== void 0 ? _a : null, name: (_b = profile.name) !== null && _b !== void 0 ? _b : null, email: (_c = profile.email) !== null && _c !== void 0 ? _c : null, first_name: (_d = profile.first_name) !== null && _d !== void 0 ? _d : null, last_name: (_e = profile.last_name) !== null && _e !== void 0 ? _e : null })
                });
              } else {
                const errorMessage = (_g = (_f = profile === null || profile === void 0 ? void 0 : profile.error) === null || _f === void 0 ? void 0 : _f.message) !== null && _g !== void 0 ? _g : "Failed to fetch Facebook profile";
                reject(new Error(errorMessage));
              }
            });
          });
        });
      }
      async requestTracking() {
        if (!this.appId) {
          throw new Error("Facebook App ID not set. Call initialize() first.");
        }
        return { status: "authorized" };
      }
      waitForConnection(timeoutMs = 12e4, pollIntervalMs = 500) {
        const start = Date.now();
        return new Promise((resolve, reject) => {
          let finished = false;
          const pollStatus = () => {
            if (finished)
              return;
            FB.getLoginStatus((response) => {
              var _a;
              if (finished)
                return;
              if (response.status === "connected" && ((_a = response.authResponse) === null || _a === void 0 ? void 0 : _a.accessToken)) {
                finished = true;
                resolve(response);
                return;
              }
              if (response.status === "not_authorized" || response.status === "unknown") {
                finished = true;
                reject(createUserCancelledError("Facebook login was cancelled."));
                return;
              }
              if (Date.now() - start >= timeoutMs) {
                finished = true;
                reject(new Error("Facebook login failed or timed out"));
                return;
              }
              setTimeout(pollStatus, pollIntervalMs);
            });
          };
          pollStatus();
        });
      }
      async loadFacebookScript(locale) {
        if (this.scriptLoaded)
          return;
        const existingScript = document.querySelector('script[src*="connect.facebook.net"]');
        if (existingScript) {
          existingScript.remove();
        }
        return this.loadScript(`https://connect.facebook.net/${locale}/sdk.js`).then(() => {
          this.scriptLoaded = true;
        });
      }
    };
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/web-auth-popup-close.js
function nextPopupClosePollState(closed, state, nowMs, graceMs = POPUP_CLOSED_CANCEL_GRACE_MS) {
  if (!closed) {
    return { state: { graceStartedAtMs: null }, shouldCancel: false };
  }
  if (state.graceStartedAtMs == null) {
    return { state: { graceStartedAtMs: nowMs }, shouldCancel: false };
  }
  if (nowMs - state.graceStartedAtMs >= graceMs) {
    return { state, shouldCancel: true };
  }
  return { state, shouldCancel: false };
}
var POPUP_CLOSED_CANCEL_GRACE_MS;
var init_web_auth_popup_close = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/web-auth-popup-close.js"() {
    POPUP_CLOSED_CANCEL_GRACE_MS = 2500;
  }
});

// node_modules/@capgo/capacitor-social-login/dist/esm/web.js
var web_exports = {};
__export(web_exports, {
  SocialLoginWeb: () => SocialLoginWeb
});
var SocialLoginWeb;
var init_web = __esm({
  "node_modules/@capgo/capacitor-social-login/dist/esm/web.js"() {
    init_dist();
    init_apple_provider();
    init_errors();
    init_facebook_provider();
    init_google_provider();
    init_linkedin_provider();
    init_oauth_popup_bridge();
    init_oauth2_provider();
    init_telegram_provider();
    init_tiktok_provider();
    init_twitter_provider();
    init_web_auth_popup_close();
    SocialLoginWeb = class _SocialLoginWeb extends WebPlugin {
      constructor() {
        super();
        this.webAuthPopupInProgress = false;
        this.googleProvider = new GoogleSocialLogin();
        this.appleProvider = new AppleSocialLogin();
        this.facebookProvider = new FacebookSocialLogin();
        this.twitterProvider = new TwitterSocialLogin();
        this.telegramProvider = new TelegramSocialLogin();
        this.oauth2Provider = new OAuth2SocialLogin();
        if (shouldAutoFinishOAuthRedirect()) {
          this.finishOAuthRedirectInPopup().catch((error) => {
            console.error("Failed to finish OAuth redirect", error);
            try {
              window.close();
            } catch (_a) {
            }
          });
        }
      }
      async parseRedirectResult() {
        var _a;
        const url = new URL(window.location.href);
        const stateRaw = localStorage.getItem(_SocialLoginWeb.OAUTH_STATE_KEY);
        let provider = null;
        let state;
        let nonce;
        if (stateRaw) {
          try {
            const parsed = JSON.parse(stateRaw);
            provider = (_a = parsed.provider) !== null && _a !== void 0 ? _a : null;
            state = parsed.state;
            nonce = parsed.nonce;
          } catch (_b) {
            provider = stateRaw === "true" ? "google" : null;
          }
        }
        let result;
        switch (provider) {
          case "twitter":
            result = await this.twitterProvider.handleOAuthRedirect(url, state);
            break;
          case "telegram":
            result = await this.telegramProvider.handleOAuthRedirect(url, state);
            break;
          case "oauth2":
            result = await this.oauth2Provider.handleOAuthRedirect(url, state);
            break;
          case "google":
          default:
            result = this.googleProvider.handleOAuthRedirect(url);
            break;
        }
        return { provider, state, nonce, result };
      }
      async finishOAuthRedirectInPopup() {
        var _a, _b, _c;
        const parsed = await this.parseRedirectResult();
        const nonceOrState = (_a = parsed.nonce) !== null && _a !== void 0 ? _a : parsed.state;
        let message;
        if (!parsed.result) {
          message = {
            type: "oauth-error",
            provider: parsed.provider,
            error: "OAuth redirect did not contain expected parameters."
          };
        } else if ("error" in parsed.result) {
          const resolvedProvider = (_b = parsed.provider) !== null && _b !== void 0 ? _b : null;
          const error = inferUserCancelledError(parsed.result.error);
          message = Object.assign({ type: "oauth-error", provider: resolvedProvider, error: error.message }, error.code ? { code: error.code } : null);
        } else {
          message = Object.assign({ type: "oauth-response", provider: parsed.result.provider }, parsed.result.result);
        }
        deliverOAuthResult((_c = parsed.provider) !== null && _c !== void 0 ? _c : "google", nonceOrState, message);
        clearOAuthPopupMarker();
        try {
          window.close();
        } catch (_d) {
        }
      }
      async initialize(options) {
        var _a, _b, _c, _d, _e, _f;
        const initPromises = [];
        if ((_a = options.google) === null || _a === void 0 ? void 0 : _a.webClientId) {
          initPromises.push(this.googleProvider.initialize(options.google.webClientId, options.google.mode, options.google.hostedDomain, options.google.redirectUrl));
        }
        if ((_b = options.apple) === null || _b === void 0 ? void 0 : _b.clientId) {
          initPromises.push(this.appleProvider.initialize(options.apple.clientId, options.apple.redirectUrl, options.apple.useProperTokenExchange));
        }
        if ((_c = options.facebook) === null || _c === void 0 ? void 0 : _c.appId) {
          initPromises.push(this.facebookProvider.initialize(options.facebook.appId, options.facebook.locale));
        }
        if ((_d = options.twitter) === null || _d === void 0 ? void 0 : _d.clientId) {
          initPromises.push(this.twitterProvider.initialize(options.twitter.clientId, options.twitter.redirectUrl, options.twitter.defaultScopes, options.twitter.forceLogin, options.twitter.audience));
        }
        if ((_e = options.telegram) === null || _e === void 0 ? void 0 : _e.botId) {
          this.telegramProvider.initialize(options.telegram.botId, options.telegram.requestAccess, options.telegram.redirectUrl, options.telegram.origin, options.telegram.languageCode);
        }
        const oauth2Configs = Object.assign({}, (_f = options.oauth2) !== null && _f !== void 0 ? _f : {});
        if (options.linkedin && !oauth2Configs[LINKEDIN_PROVIDER_ID]) {
          oauth2Configs[LINKEDIN_PROVIDER_ID] = buildLinkedInOAuthConfig(options.linkedin);
        }
        if (options.tiktok) {
          if (!options.tiktok.clientKey || !options.tiktok.redirectUrl) {
            throw new Error("tiktok.clientKey and tiktok.redirectUrl are required");
          }
          if (!oauth2Configs[TIKTOK_PROVIDER_ID]) {
            oauth2Configs[TIKTOK_PROVIDER_ID] = buildTikTokOAuthConfig(options.tiktok);
          }
        }
        if (Object.keys(oauth2Configs).length > 0) {
          initPromises.push(this.oauth2Provider.initializeProviders(oauth2Configs));
        }
        await Promise.all(initPromises);
      }
      async login(options) {
        var _a;
        switch (options.provider) {
          case "google":
            return this.googleProvider.login(options.options);
          case "apple":
            return this.appleProvider.login(options.options);
          case "facebook":
            return this.facebookProvider.login(options.options);
          case "twitter":
            return this.twitterProvider.login(options.options);
          case "telegram":
            return this.telegramProvider.login(options.options);
          case "linkedin": {
            const linkedInOptions = (_a = options.options) !== null && _a !== void 0 ? _a : {};
            const oauthOptions = buildLinkedInLoginOptions(linkedInOptions);
            if (oauthOptions.flow === "redirect" && oauthOptions.state) {
              markLinkedInRedirectPending(oauthOptions.state);
            }
            const response = await this.oauth2Provider.login(oauthOptions);
            return asLinkedInLoginResult(response);
          }
          case "tiktok": {
            const response = await this.oauth2Provider.login(buildTikTokLoginOptions(options.options));
            return asTikTokLoginResult(response);
          }
          case "oauth2":
            return this.oauth2Provider.login(options.options);
          default:
            throw new Error(`Login for ${options.provider} is not implemented on web`);
        }
      }
      async logout(options) {
        switch (options.provider) {
          case "google":
            return this.googleProvider.logout();
          case "apple":
            return this.appleProvider.logout();
          case "facebook":
            return this.facebookProvider.logout();
          case "twitter":
            return this.twitterProvider.logout();
          case "telegram":
            return this.telegramProvider.logout();
          case "linkedin":
            return this.oauth2Provider.logout(LINKEDIN_PROVIDER_ID);
          case "tiktok":
            return this.oauth2Provider.logout(TIKTOK_PROVIDER_ID);
          case "oauth2":
            if (!options.providerId) {
              throw new Error("providerId is required for oauth2 logout");
            }
            return this.oauth2Provider.logout(options.providerId);
          default:
            throw new Error(`Logout for ${options.provider} is not implemented`);
        }
      }
      async isLoggedIn(options) {
        switch (options.provider) {
          case "google":
            return this.googleProvider.isLoggedIn();
          case "apple":
            return this.appleProvider.isLoggedIn();
          case "facebook":
            return this.facebookProvider.isLoggedIn();
          case "twitter":
            return this.twitterProvider.isLoggedIn();
          case "telegram":
            return this.telegramProvider.isLoggedIn();
          case "linkedin":
            return this.oauth2Provider.isLoggedIn(LINKEDIN_PROVIDER_ID);
          case "tiktok":
            return this.oauth2Provider.isLoggedIn(TIKTOK_PROVIDER_ID);
          case "oauth2":
            if (!options.providerId) {
              throw new Error("providerId is required for oauth2 isLoggedIn");
            }
            return this.oauth2Provider.isLoggedIn(options.providerId);
          default:
            throw new Error(`isLoggedIn for ${options.provider} is not implemented`);
        }
      }
      async getAuthorizationCode(options) {
        switch (options.provider) {
          case "google":
            return this.googleProvider.getAuthorizationCode();
          case "apple":
            return this.appleProvider.getAuthorizationCode();
          case "facebook":
            return this.facebookProvider.getAuthorizationCode();
          case "twitter":
            return this.twitterProvider.getAuthorizationCode();
          case "linkedin":
            return this.oauth2Provider.getAuthorizationCode(LINKEDIN_PROVIDER_ID);
          case "tiktok":
            return this.oauth2Provider.getAuthorizationCode(TIKTOK_PROVIDER_ID);
          case "oauth2":
            if (!options.providerId) {
              throw new Error("providerId is required for oauth2 getAuthorizationCode");
            }
            return this.oauth2Provider.getAuthorizationCode(options.providerId);
          default:
            throw new Error(`getAuthorizationCode for ${options.provider} is not implemented`);
        }
      }
      async refresh(options) {
        switch (options.provider) {
          case "google":
            return this.googleProvider.refresh();
          case "apple":
            return this.appleProvider.refresh();
          case "facebook":
            return this.facebookProvider.refresh(options.options);
          case "twitter":
            return this.twitterProvider.refresh();
          case "telegram":
            return this.telegramProvider.refresh();
          case "linkedin":
            return this.oauth2Provider.refresh(LINKEDIN_PROVIDER_ID);
          case "tiktok":
            return this.oauth2Provider.refresh(TIKTOK_PROVIDER_ID);
          case "oauth2": {
            const oauth2Options = options.options;
            if (!(oauth2Options === null || oauth2Options === void 0 ? void 0 : oauth2Options.providerId)) {
              throw new Error("providerId is required for oauth2 refresh");
            }
            return this.oauth2Provider.refresh(oauth2Options.providerId);
          }
          default:
            throw new Error(`Refresh for ${options.provider} is not implemented`);
        }
      }
      async providerSpecificCall(options) {
        var _a;
        switch (options.call) {
          case "facebook#getProfile": {
            const fields = (_a = options.options) === null || _a === void 0 ? void 0 : _a.fields;
            return this.facebookProvider.getProfile(fields);
          }
          case "facebook#requestTracking":
            return this.facebookProvider.requestTracking();
          case "google#createRestoreCredential":
          case "google#getRestoreCredential":
          case "google#clearRestoreCredential":
            throw new Error(`${options.call} is only available on Android`);
          default:
            throw new Error(`Provider specific call for ${options.call} is not implemented`);
        }
      }
      async refreshToken(options) {
        if (options.provider === "linkedin") {
          return this.oauth2Provider.refreshToken(LINKEDIN_PROVIDER_ID, options.refreshToken, options.additionalParameters);
        }
        if (options.provider === "tiktok") {
          return this.oauth2Provider.refreshToken(TIKTOK_PROVIDER_ID, options.refreshToken, options.additionalParameters);
        }
        if (options.provider !== "oauth2") {
          throw new Error("refreshToken is only implemented for oauth2, linkedin, and tiktok on web");
        }
        return this.oauth2Provider.refreshToken(options.providerId, options.refreshToken, options.additionalParameters);
      }
      async handleRedirectCallback() {
        var _a;
        const parsed = await this.parseRedirectResult();
        const callbackState = (_a = parsed.state) !== null && _a !== void 0 ? _a : new URL(window.location.href).searchParams.get("state");
        const pendingLinkedInRedirect = consumeLinkedInRedirectPending(callbackState);
        const result = parsed.result;
        if (!result)
          return null;
        if ("error" in result) {
          throw inferUserCancelledError(result.error);
        }
        if (pendingLinkedInRedirect && isLinkedInOAuthResult(result)) {
          return asLinkedInLoginResult(result);
        }
        if (isTikTokOAuthResult(result)) {
          return asTikTokLoginResult(result);
        }
        return result;
      }
      async decodeIdToken(options) {
        var _a;
        const token = (_a = options === null || options === void 0 ? void 0 : options.idToken) !== null && _a !== void 0 ? _a : options === null || options === void 0 ? void 0 : options.token;
        if (!token) {
          throw new Error("idToken (or token) is required");
        }
        const claims = this.oauth2Provider.decodeIdToken(token);
        return { claims };
      }
      async getAccessTokenExpirationDate(options) {
        if (typeof (options === null || options === void 0 ? void 0 : options.accessTokenExpirationDate) !== "number") {
          throw new Error("accessTokenExpirationDate is required");
        }
        return { date: new Date(options.accessTokenExpirationDate).toISOString() };
      }
      async isAccessTokenAvailable(options) {
        var _a;
        const token = (_a = options === null || options === void 0 ? void 0 : options.accessToken) !== null && _a !== void 0 ? _a : null;
        return { isAvailable: typeof token === "string" && token.length > 0 };
      }
      async isAccessTokenExpired(options) {
        if (typeof (options === null || options === void 0 ? void 0 : options.accessTokenExpirationDate) !== "number") {
          throw new Error("accessTokenExpirationDate is required");
        }
        return { isExpired: options.accessTokenExpirationDate <= Date.now() };
      }
      async isRefreshTokenAvailable(options) {
        var _a;
        const token = (_a = options === null || options === void 0 ? void 0 : options.refreshToken) !== null && _a !== void 0 ? _a : null;
        return { isAvailable: typeof token === "string" && token.length > 0 };
      }
      async getPluginVersion() {
        return { version: "web" };
      }
      async openSecureWindow(options) {
        const callbackURL = await this.runWebAuthPopup({
          url: options.authEndpoint,
          redirectPrefix: options.redirectUri,
          broadcastChannelName: options.broadcastChannelName
        });
        return { redirectedUri: callbackURL };
      }
      async openAuthSession(options) {
        var _a;
        const redirectPrefixes = [`${options.callbackURLScheme}://`];
        try {
          const authUrl = new URL(options.url);
          const redirectUri = authUrl.searchParams.get("redirect_uri");
          if (redirectUri && /^https?:\/\//i.test(redirectUri) && !redirectPrefixes.includes(redirectUri)) {
            redirectPrefixes.unshift(redirectUri);
          }
        } catch (_b) {
        }
        const callbackURL = await this.runWebAuthPopup({
          url: options.url,
          redirectPrefixes,
          broadcastChannelName: (_a = options.broadcastChannelName) !== null && _a !== void 0 ? _a : "capgo-auth-session"
        });
        return { callbackURL };
      }
      runWebAuthPopup(options) {
        var _a;
        if (this.webAuthPopupInProgress) {
          return Promise.reject(new Error("Another auth session is already in progress"));
        }
        this.webAuthPopupInProgress = true;
        let popup = null;
        let bc = null;
        let pollTimer = 0;
        let timeoutTimer = 0;
        const releasePopupGuard = () => {
          this.webAuthPopupInProgress = false;
          if (pollTimer) {
            window.clearInterval(pollTimer);
            pollTimer = 0;
          }
          if (timeoutTimer) {
            window.clearTimeout(timeoutTimer);
            timeoutTimer = 0;
          }
          if (bc) {
            try {
              bc.close();
            } catch (_a2) {
            }
            bc = null;
          }
        };
        try {
          const w = 600;
          const h = 550;
          const settings = [
            ["width", w],
            ["height", h],
            ["left", screen.width / 2 - w / 2],
            ["top", screen.height / 2 - h / 2]
          ].map((x) => x.join("=")).join(",");
          popup = window.open(options.url, "Authorization", settings);
          if (!popup) {
            releasePopupGuard();
            return Promise.reject(new Error("Unable to open authorization popup. Allow popups for this origin."));
          }
          if (typeof popup.focus === "function") {
            popup.focus();
          }
          const channelName = (_a = options.broadcastChannelName) !== null && _a !== void 0 ? _a : "oauth-channel";
          bc = new BroadcastChannel(channelName);
        } catch (error) {
          releasePopupGuard();
          if (popup && !popup.closed) {
            try {
              popup.close();
            } catch (_b) {
            }
          }
          throw error;
        }
        const activePopup = popup;
        const activeBc = bc;
        if (!activeBc) {
          releasePopupGuard();
          return Promise.reject(new Error("Unable to open authorization channel"));
        }
        return new Promise((resolve, reject) => {
          var _a2;
          let settled = false;
          const prefixes = (_a2 = options.redirectPrefixes) !== null && _a2 !== void 0 ? _a2 : options.redirectPrefix != null ? [options.redirectPrefix] : [];
          const finish = (handler) => {
            if (settled) {
              return;
            }
            settled = true;
            releasePopupGuard();
            handler();
          };
          activeBc.addEventListener("message", (event) => {
            var _a3;
            const data = typeof event.data === "string" ? event.data : String((_a3 = event.data) !== null && _a3 !== void 0 ? _a3 : "");
            if (prefixes.some((prefix) => data.startsWith(prefix))) {
              finish(() => resolve(data));
              return;
            }
            const looksLikeRedirect = /^https?:\/\//i.test(data) || /^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(data);
            if (looksLikeRedirect) {
              finish(() => reject(new Error("Redirect URI does not match expected prefix. Received: " + data + " Expected one of: " + prefixes.join(", "))));
            }
          });
          let popupClosePollState = { graceStartedAtMs: null };
          pollTimer = window.setInterval(() => {
            try {
              const closed = activePopup.closed;
              const pollResult = nextPopupClosePollState(closed, popupClosePollState, Date.now());
              popupClosePollState = pollResult.state;
              if (pollResult.shouldCancel) {
                finish(() => reject(createUserCancelledError("User cancelled authorization")));
              }
            } catch (_a3) {
              window.clearInterval(pollTimer);
              pollTimer = 0;
            }
          }, 500);
          timeoutTimer = window.setTimeout(() => {
            finish(() => reject(new Error("The sign-in flow timed out")));
          }, 5 * 6e4);
        });
      }
    };
    SocialLoginWeb.OAUTH_STATE_KEY = OAUTH_STATE_KEY;
  }
});

// web/src/api.js
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// node_modules/@capgo/capacitor-social-login/dist/esm/social-login.js
init_tslib_es6();
init_dist();

// node_modules/@capgo/capacitor-social-login/dist/esm/oauth-popup-redirect.js
init_errors();
init_google_provider();
init_oauth_popup_bridge();
init_oauth2_provider();
init_telegram_provider();
init_twitter_provider();
async function parseRedirectResult() {
  var _a;
  const url = new URL(window.location.href);
  const stateRaw = localStorage.getItem(OAUTH_STATE_KEY);
  let provider = null;
  let state;
  let nonce;
  if (stateRaw) {
    try {
      const parsed = JSON.parse(stateRaw);
      provider = (_a = parsed.provider) !== null && _a !== void 0 ? _a : null;
      state = parsed.state;
      nonce = parsed.nonce;
    } catch (_b) {
      provider = stateRaw === "true" ? "google" : null;
    }
  }
  const googleProvider = new GoogleSocialLogin();
  const oauth2Provider = new OAuth2SocialLogin();
  const twitterProvider = new TwitterSocialLogin();
  const telegramProvider = new TelegramSocialLogin();
  let result;
  switch (provider) {
    case "twitter":
      result = await twitterProvider.handleOAuthRedirect(url, state);
      break;
    case "telegram":
      result = await telegramProvider.handleOAuthRedirect(url, state);
      break;
    case "oauth2":
      result = await oauth2Provider.handleOAuthRedirect(url, state);
      break;
    case "google":
    default:
      result = googleProvider.handleOAuthRedirect(url);
      break;
  }
  return { provider, state, nonce, result };
}
function buildOAuthMessage(parsed) {
  const { result } = parsed;
  if (!result)
    return null;
  if ("error" in result) {
    const error = inferUserCancelledError(result.error);
    return Object.assign({ type: "oauth-error", provider: parsed.provider, error: error.message }, error.code ? { code: error.code } : null);
  }
  return Object.assign({ type: "oauth-response", provider: result.provider }, result.result);
}
async function finishOAuthRedirectInPopup() {
  var _a, _b, _c, _d, _e;
  const parsed = await parseRedirectResult();
  const nonceOrState = (_a = parsed.nonce) !== null && _a !== void 0 ? _a : parsed.state;
  const message = buildOAuthMessage(parsed);
  if (!message) {
    if (shouldAutoFinishOAuthRedirect()) {
      await new Promise((resolve) => setTimeout(resolve, 100));
      const retryParsed = await parseRedirectResult();
      const retryMessage = buildOAuthMessage(retryParsed);
      if (retryMessage) {
        deliverOAuthResult((_b = retryParsed.provider) !== null && _b !== void 0 ? _b : "google", (_c = retryParsed.nonce) !== null && _c !== void 0 ? _c : retryParsed.state, retryMessage);
      } else {
        deliverOAuthResult((_d = parsed.provider) !== null && _d !== void 0 ? _d : "google", nonceOrState, {
          type: "oauth-error",
          provider: parsed.provider,
          error: "OAuth redirect did not contain expected parameters."
        });
      }
    }
  } else {
    deliverOAuthResult((_e = parsed.provider) !== null && _e !== void 0 ? _e : "google", nonceOrState, message);
  }
  clearOAuthPopupMarker();
  try {
    window.close();
  } catch (_f) {
  }
}
function onHashChange() {
  if (!shouldAutoFinishOAuthRedirect())
    return;
  void finishOAuthRedirectInPopup();
}
function initOAuthPopupRedirectHandler() {
  if (typeof window === "undefined")
    return;
  if (shouldAutoFinishOAuthRedirect()) {
    void finishOAuthRedirectInPopup();
  }
  window.addEventListener("hashchange", onHashChange);
}
initOAuthPopupRedirectHandler();

// node_modules/@capgo/capacitor-social-login/dist/esm/social-login.js
init_linkedin_provider();
init_tiktok_provider();
var GOOGLE_OFFLINE_REFRESH_MESSAGE2 = "Google refresh() is not available when using offline mode. Offline mode only returns serverAuthCode for backend token exchange. Send serverAuthCode to your backend and refresh tokens there, or switch google.mode to 'online' for client-side refresh.";
var rawSocialLogin = registerPlugin("SocialLogin", {
  web: () => Promise.resolve().then(() => (init_web(), web_exports)).then((m) => new m.SocialLoginWeb())
});
var SocialLoginClient = class {
  normalizeInitializeOptions(options) {
    var _a, _b;
    let next = options;
    if (next.linkedin) {
      const { linkedin, oauth2 } = next, rest = __rest(next, ["linkedin", "oauth2"]);
      next = Object.assign(Object.assign({}, rest), { linkedin, oauth2: Object.assign(Object.assign({}, oauth2 !== null && oauth2 !== void 0 ? oauth2 : {}), { [LINKEDIN_PROVIDER_ID]: (_a = oauth2 === null || oauth2 === void 0 ? void 0 : oauth2[LINKEDIN_PROVIDER_ID]) !== null && _a !== void 0 ? _a : buildLinkedInOAuthConfig(linkedin) }) });
    }
    if (next.tiktok) {
      if (!next.tiktok.clientKey || !next.tiktok.redirectUrl) {
        throw new Error("tiktok.clientKey and tiktok.redirectUrl are required");
      }
      const { tiktok, oauth2 } = next, rest = __rest(next, ["tiktok", "oauth2"]);
      next = Object.assign(Object.assign({}, rest), { tiktok, oauth2: Object.assign(Object.assign({}, oauth2 !== null && oauth2 !== void 0 ? oauth2 : {}), { [TIKTOK_PROVIDER_ID]: (_b = oauth2 === null || oauth2 === void 0 ? void 0 : oauth2[TIKTOK_PROVIDER_ID]) !== null && _b !== void 0 ? _b : buildTikTokOAuthConfig(tiktok) }) });
    }
    return next;
  }
  constructor() {
    this.initialize = this.initialize.bind(this);
    this.refresh = this.refresh.bind(this);
  }
  async initialize(options) {
    const normalized = this.normalizeInitializeOptions(options);
    await rawSocialLogin.initialize(normalized);
    this.initializeOptions = normalized;
  }
  async login(options) {
    var _a;
    if (options.provider === "linkedin") {
      const linkedInOptions = (_a = options.options) !== null && _a !== void 0 ? _a : {};
      const oauthOptions = buildLinkedInLoginOptions(linkedInOptions);
      if (oauthOptions.flow === "redirect" && oauthOptions.state) {
        markLinkedInRedirectPending(oauthOptions.state);
      }
      const response = await rawSocialLogin.login({
        provider: "oauth2",
        options: oauthOptions
      });
      return asLinkedInLoginResult(response);
    }
    if (options.provider === "tiktok") {
      const response = await rawSocialLogin.login({
        provider: "oauth2",
        options: buildTikTokLoginOptions(options.options)
      });
      return asTikTokLoginResult(response);
    }
    return rawSocialLogin.login(options);
  }
  async logout(options) {
    if (options.provider === "linkedin") {
      return rawSocialLogin.logout({ provider: "oauth2", providerId: LINKEDIN_PROVIDER_ID });
    }
    if (options.provider === "tiktok") {
      return rawSocialLogin.logout({ provider: "oauth2", providerId: TIKTOK_PROVIDER_ID });
    }
    return rawSocialLogin.logout(options);
  }
  async isLoggedIn(options) {
    if (options.provider === "linkedin") {
      return rawSocialLogin.isLoggedIn({ provider: "oauth2", providerId: LINKEDIN_PROVIDER_ID });
    }
    if (options.provider === "tiktok") {
      return rawSocialLogin.isLoggedIn({ provider: "oauth2", providerId: TIKTOK_PROVIDER_ID });
    }
    return rawSocialLogin.isLoggedIn(options);
  }
  async getAuthorizationCode(options) {
    if (options.provider === "linkedin") {
      return rawSocialLogin.getAuthorizationCode({ provider: "oauth2", providerId: LINKEDIN_PROVIDER_ID });
    }
    if (options.provider === "tiktok") {
      return rawSocialLogin.getAuthorizationCode({ provider: "oauth2", providerId: TIKTOK_PROVIDER_ID });
    }
    return rawSocialLogin.getAuthorizationCode(options);
  }
  async refresh(options) {
    var _a, _b, _c;
    if (options.provider === "google" && ((_b = (_a = this.initializeOptions) === null || _a === void 0 ? void 0 : _a.google) === null || _b === void 0 ? void 0 : _b.mode) === "offline") {
      console.warn(`[SocialLogin] ${GOOGLE_OFFLINE_REFRESH_MESSAGE2}`);
    }
    if (options.provider === "linkedin") {
      return rawSocialLogin.refresh({
        provider: "oauth2",
        options: buildLinkedInLoginOptions((_c = options.options) !== null && _c !== void 0 ? _c : {})
      });
    }
    if (options.provider === "tiktok") {
      return rawSocialLogin.refresh({
        provider: "oauth2",
        options: buildTikTokLoginOptions(options.options)
      });
    }
    return rawSocialLogin.refresh(options);
  }
  async refreshToken(options) {
    if (options.provider === "linkedin") {
      return rawSocialLogin.refreshToken({
        provider: "oauth2",
        providerId: LINKEDIN_PROVIDER_ID,
        refreshToken: options.refreshToken,
        additionalParameters: options.additionalParameters
      });
    }
    if (options.provider === "tiktok") {
      return rawSocialLogin.refreshToken({
        provider: "oauth2",
        providerId: TIKTOK_PROVIDER_ID,
        refreshToken: options.refreshToken,
        additionalParameters: options.additionalParameters
      });
    }
    return rawSocialLogin.refreshToken(options);
  }
  async handleRedirectCallback() {
    const result = await rawSocialLogin.handleRedirectCallback();
    if (result && isTikTokOAuthResult(result)) {
      return asTikTokLoginResult(result);
    }
    return result;
  }
  async decodeIdToken(options) {
    return rawSocialLogin.decodeIdToken(options);
  }
  async getAccessTokenExpirationDate(options) {
    return rawSocialLogin.getAccessTokenExpirationDate(options);
  }
  async isAccessTokenAvailable(options) {
    return rawSocialLogin.isAccessTokenAvailable(options);
  }
  async isAccessTokenExpired(options) {
    return rawSocialLogin.isAccessTokenExpired(options);
  }
  async isRefreshTokenAvailable(options) {
    return rawSocialLogin.isRefreshTokenAvailable(options);
  }
  async providerSpecificCall(options) {
    return rawSocialLogin.providerSpecificCall(options);
  }
  async getPluginVersion() {
    return rawSocialLogin.getPluginVersion();
  }
  async openSecureWindow(options) {
    return rawSocialLogin.openSecureWindow(options);
  }
  async openAuthSession(options) {
    return rawSocialLogin.openAuthSession(options);
  }
};
var SocialLogin = new SocialLoginClient();

// node_modules/@capgo/capacitor-social-login/dist/esm/auth-connect.js
init_tslib_es6();
var AUTH_CONNECT_PROVIDERS = ["auth0", "azure", "cognito", "okta", "onelogin"];
var DEFAULT_SCOPES = {
  auth0: "openid profile email offline_access",
  azure: "openid profile email",
  cognito: "openid profile email",
  okta: "openid profile email offline_access",
  onelogin: "openid profile email"
};
var DEFAULT_RESOURCE_URLS = {
  azure: "https://graph.microsoft.com/v1.0/me"
};
var DEFAULT_AUTHORITY_HOST = "https://login.microsoftonline.com";
var ensureProtocol = (value) => {
  if (value.startsWith("http://") || value.startsWith("https://")) {
    return value;
  }
  return `https://${value}`;
};
var trimTrailingSlash = (value) => value.replace(/\/+$/, "");
var joinUrl = (base, path) => {
  const sanitizedBase = trimTrailingSlash(base);
  const sanitizedPath = path.replace(/^\/+/, "");
  return `${sanitizedBase}/${sanitizedPath}`;
};
var mergeRecords = (base, overrides) => {
  if (!base && !overrides) {
    return void 0;
  }
  return Object.assign(Object.assign({}, base !== null && base !== void 0 ? base : {}), overrides !== null && overrides !== void 0 ? overrides : {});
};
var validatePreset = (providerId, preset) => {
  if (!preset.clientId) {
    throw new Error(`[authConnect] ${providerId} requires clientId.`);
  }
  if (!preset.redirectUrl) {
    throw new Error(`[authConnect] ${providerId} requires redirectUrl.`);
  }
};
var buildAuth0Config = (preset) => {
  validatePreset("auth0", preset);
  if (!preset.domain) {
    throw new Error("[authConnect] auth0 requires domain.");
  }
  const base = trimTrailingSlash(ensureProtocol(preset.domain));
  return buildConfigFromPreset("auth0", preset, {
    authorizationBaseUrl: joinUrl(base, "authorize"),
    accessTokenEndpoint: joinUrl(base, "oauth/token"),
    resourceUrl: joinUrl(base, "userinfo"),
    logoutUrl: joinUrl(base, "v2/logout"),
    additionalParameters: preset.audience ? { audience: preset.audience } : void 0
  });
};
var buildAzureConfig = (preset) => {
  var _a, _b;
  validatePreset("azure", preset);
  const tenantId = (_a = preset.tenantId) !== null && _a !== void 0 ? _a : "common";
  const authorityHost = trimTrailingSlash(ensureProtocol((_b = preset.authorityHost) !== null && _b !== void 0 ? _b : DEFAULT_AUTHORITY_HOST));
  const base = joinUrl(authorityHost, `${tenantId}/oauth2/v2.0`);
  return buildConfigFromPreset("azure", preset, {
    authorizationBaseUrl: joinUrl(base, "authorize"),
    accessTokenEndpoint: joinUrl(base, "token"),
    resourceUrl: DEFAULT_RESOURCE_URLS.azure
  });
};
var buildCognitoConfig = (preset) => {
  validatePreset("cognito", preset);
  if (!preset.domain) {
    throw new Error("[authConnect] cognito requires domain.");
  }
  const base = trimTrailingSlash(ensureProtocol(preset.domain));
  return buildConfigFromPreset("cognito", preset, {
    authorizationBaseUrl: joinUrl(base, "oauth2/authorize"),
    accessTokenEndpoint: joinUrl(base, "oauth2/token"),
    resourceUrl: joinUrl(base, "oauth2/userInfo"),
    logoutUrl: joinUrl(base, "logout")
  });
};
var buildOktaConfig = (preset) => {
  validatePreset("okta", preset);
  if (!preset.issuer) {
    throw new Error("[authConnect] okta requires issuer.");
  }
  const base = trimTrailingSlash(ensureProtocol(preset.issuer));
  return buildConfigFromPreset("okta", preset, {
    authorizationBaseUrl: joinUrl(base, "v1/authorize"),
    accessTokenEndpoint: joinUrl(base, "v1/token"),
    resourceUrl: joinUrl(base, "v1/userinfo"),
    logoutUrl: joinUrl(base, "v1/logout")
  });
};
var buildOneLoginConfig = (preset) => {
  validatePreset("onelogin", preset);
  if (!preset.issuer) {
    throw new Error("[authConnect] onelogin requires issuer.");
  }
  const base = trimTrailingSlash(ensureProtocol(preset.issuer));
  return buildConfigFromPreset("onelogin", preset, {
    authorizationBaseUrl: joinUrl(base, "auth"),
    accessTokenEndpoint: joinUrl(base, "token"),
    resourceUrl: joinUrl(base, "me"),
    logoutUrl: joinUrl(base, "logout")
  });
};
var buildConfigFromPreset = (providerId, preset, defaults) => {
  var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k, _l, _m;
  const additionalParameters = mergeRecords(defaults.additionalParameters, preset.additionalParameters);
  const additionalResourceHeaders = mergeRecords(defaults.additionalResourceHeaders, preset.additionalResourceHeaders);
  const config = {
    appId: preset.clientId,
    authorizationBaseUrl: (_b = (_a = preset.authorizationBaseUrl) !== null && _a !== void 0 ? _a : defaults.authorizationBaseUrl) !== null && _b !== void 0 ? _b : "",
    accessTokenEndpoint: (_c = preset.accessTokenEndpoint) !== null && _c !== void 0 ? _c : defaults.accessTokenEndpoint,
    redirectUrl: preset.redirectUrl,
    resourceUrl: (_d = preset.resourceUrl) !== null && _d !== void 0 ? _d : defaults.resourceUrl,
    responseType: (_f = (_e = preset.responseType) !== null && _e !== void 0 ? _e : defaults.responseType) !== null && _f !== void 0 ? _f : "code",
    pkceEnabled: (_h = (_g = preset.pkceEnabled) !== null && _g !== void 0 ? _g : defaults.pkceEnabled) !== null && _h !== void 0 ? _h : true,
    scope: (_k = (_j = preset.scope) !== null && _j !== void 0 ? _j : defaults.scope) !== null && _k !== void 0 ? _k : DEFAULT_SCOPES[providerId],
    additionalParameters,
    additionalResourceHeaders,
    logoutUrl: (_l = preset.logoutUrl) !== null && _l !== void 0 ? _l : defaults.logoutUrl,
    logsEnabled: (_m = preset.logsEnabled) !== null && _m !== void 0 ? _m : defaults.logsEnabled
  };
  if (!config.authorizationBaseUrl) {
    throw new Error(`[authConnect] ${providerId} authorizationBaseUrl is required.`);
  }
  return config;
};
var buildAuthConnectProviders = (presets) => {
  if (!presets) {
    return {};
  }
  const providers = {};
  if (presets.auth0) {
    providers.auth0 = buildAuth0Config(presets.auth0);
  }
  if (presets.azure) {
    providers.azure = buildAzureConfig(presets.azure);
  }
  if (presets.cognito) {
    providers.cognito = buildCognitoConfig(presets.cognito);
  }
  if (presets.okta) {
    providers.okta = buildOktaConfig(presets.okta);
  }
  if (presets.onelogin) {
    providers.onelogin = buildOneLoginConfig(presets.onelogin);
  }
  return providers;
};
var isAuthConnectProvider = (provider) => AUTH_CONNECT_PROVIDERS.includes(provider);
var isAuthConnectProviderOptions = (options) => isAuthConnectProvider(options.provider);
var isAuthConnectLoginOptions = (options) => isAuthConnectProvider(options.provider);
var mapLoginOptions = (options) => {
  var _a;
  if (isAuthConnectLoginOptions(options)) {
    return {
      provider: "oauth2",
      options: Object.assign({ providerId: options.provider }, (_a = options.options) !== null && _a !== void 0 ? _a : {})
    };
  }
  return options;
};
var mapProviderOptions = (options) => {
  if (isAuthConnectProviderOptions(options)) {
    return {
      provider: "oauth2",
      providerId: options.provider
    };
  }
  return options;
};
var mapRefreshOptions = (options) => mapLoginOptions(options);
var mergeOAuth2Configs = (presets, oauth2) => {
  if (!Object.keys(presets).length && !oauth2) {
    return oauth2;
  }
  return Object.assign(Object.assign({}, presets), oauth2 !== null && oauth2 !== void 0 ? oauth2 : {});
};
var createAuthConnectClient = (client) => ({
  initialize: async (options) => {
    const { authConnect, oauth2 } = options, rest = __rest(options, ["authConnect", "oauth2"]);
    const presetProviders = buildAuthConnectProviders(authConnect);
    const mergedOauth2 = mergeOAuth2Configs(presetProviders, oauth2);
    const payload = Object.assign(Object.assign({}, rest), mergedOauth2 ? { oauth2: mergedOauth2 } : {});
    return client.initialize(payload);
  },
  login: async (options) => {
    if (isAuthConnectProvider(options.provider)) {
      const mapped = mapLoginOptions(options);
      const response = await client.login(mapped);
      return {
        provider: options.provider,
        result: response.result
      };
    }
    return client.login(options);
  },
  logout: async (options) => client.logout(mapProviderOptions(options)),
  isLoggedIn: async (options) => client.isLoggedIn(mapProviderOptions(options)),
  getAuthorizationCode: async (options) => client.getAuthorizationCode(mapProviderOptions(options)),
  refresh: async (options) => client.refresh(mapRefreshOptions(options)),
  providerSpecificCall: async (options) => client.providerSpecificCall(options),
  getPluginVersion: async () => client.getPluginVersion()
});
var SocialLoginAuthConnect = createAuthConnectClient(SocialLogin);

// web/config.js
var SUPABASE_URL = "https://orkyrzwtywwxctqdzhjn.supabase.co";
var SUPABASE_ANON_KEY = "sb_publishable_3V1fjmd_qSvW1QFcNtYmrw_z-bZqPkX";

// web/src/api.js
var sb = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, { auth: { persistSession: true, autoRefreshToken: true } });
var GOOGLE_IOS_CLIENT_ID = "340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55.apps.googleusercontent.com";
var nativeSocialLoginReady = null;
async function initializeNativeSocialLogin() {
  if (!nativeSocialLoginReady) {
    nativeSocialLoginReady = SocialLogin.initialize({
      google: {
        iOSClientId: GOOGLE_IOS_CLIENT_ID,
        mode: "online"
      }
    }).catch((error) => {
      nativeSocialLoginReady = null;
      throw error;
    });
  }
  return nativeSocialLoginReady;
}
async function signInWithGoogle() {
  await initializeNativeSocialLogin();
  const response = await SocialLogin.login({
    provider: "google",
    options: { scopes: ["email", "profile"] }
  });
  const result = response?.result || {};
  const idToken = result.idToken;
  const accessToken = result.accessToken?.token;
  if (!idToken) throw new Error("Google \u043D\u0435 \u0432\u0435\u0440\u043D\u0443\u043B ID-\u0442\u043E\u043A\u0435\u043D");
  const { data, error } = await sb.auth.signInWithIdToken({
    provider: "google",
    token: idToken,
    ...accessToken ? { access_token: accessToken } : {}
  });
  if (error) throw error;
  if (!data.session) throw new Error("Google \u043F\u043E\u0434\u0442\u0432\u0435\u0440\u0434\u0438\u043B \u0432\u0445\u043E\u0434, \u043D\u043E \u0438\u0433\u0440\u043E\u0432\u0430\u044F \u0441\u0435\u0441\u0441\u0438\u044F \u043D\u0435 \u0441\u043E\u0437\u0434\u0430\u043D\u0430");
  return data;
}
async function linkGoogleToCurrentAccount() {
  const { data: before, error: sessionError } = await sb.auth.getSession();
  if (sessionError) throw sessionError;
  const currentUserId = before.session?.user?.id;
  if (!currentUserId) throw new Error("\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u0432\u043E\u0439\u0434\u0438\u0442\u0435 \u0432 \u0438\u0433\u0440\u0443 \u0447\u0435\u0440\u0435\u0437 Telegram");
  await initializeNativeSocialLogin();
  const response = await SocialLogin.login({
    provider: "google",
    options: { scopes: ["email", "profile"] }
  });
  const result = response?.result || {};
  const idToken = result.idToken;
  const accessToken = result.accessToken?.token;
  if (!idToken) throw new Error("Google \u043D\u0435 \u0432\u0435\u0440\u043D\u0443\u043B ID-\u0442\u043E\u043A\u0435\u043D");
  const { data, error } = await sb.auth.linkIdentity({
    provider: "google",
    token: idToken,
    ...accessToken ? { access_token: accessToken } : {}
  });
  if (error) throw error;
  const { data: after, error: afterError } = await sb.auth.getSession();
  if (afterError) throw afterError;
  if (after.session?.user?.id !== currentUserId) {
    throw new Error("\u0410\u043A\u043A\u0430\u0443\u043D\u0442 \u0438\u0437\u043C\u0435\u043D\u0438\u043B\u0441\u044F \u0432\u043E \u0432\u0440\u0435\u043C\u044F \u043F\u0440\u0438\u0432\u044F\u0437\u043A\u0438. \u0412\u043E\u0439\u0434\u0438\u0442\u0435 \u0447\u0435\u0440\u0435\u0437 Telegram \u0438 \u043F\u0440\u043E\u0432\u0435\u0440\u044C\u0442\u0435 \u043F\u0440\u043E\u0444\u0438\u043B\u044C.");
  }
  return data;
}
async function login() {
  const tg = window.Telegram?.WebApp;
  if (!tg?.initData) throw new Error("\u041E\u0442\u043A\u0440\u043E\u0439\u0442\u0435 \u0438\u0433\u0440\u0443 \u0438\u0437 Telegram");
  tg.ready();
  tg.expand();
  const r = await fetch(`${SUPABASE_URL}/functions/v1/telegram-auth`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: SUPABASE_ANON_KEY, Authorization: `Bearer ${SUPABASE_ANON_KEY}` },
    body: JSON.stringify({ initData: tg.initData })
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.reason || d.error || "auth_failed");
  const { error } = await sb.auth.setSession({ access_token: d.access_token, refresh_token: d.refresh_token });
  if (error) throw error;
  return d;
}
async function iosTelegramAction(action, challenge) {
  const response = await fetch(`${SUPABASE_URL}/functions/v1/ios-telegram-link`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`
    },
    body: JSON.stringify(challenge ? { action, challenge } : { action })
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = new Error(data.error || "ios_telegram_request_failed");
    error.code = data.error || "ios_telegram_request_failed";
    throw error;
  }
  return data;
}
var iosTelegramAuth = {
  createRequest: () => iosTelegramAction("create_request"),
  pollRequest: (challenge) => iosTelegramAction("poll_request", challenge),
  completeRequest: async (challenge) => {
    const data = await iosTelegramAction("complete_request", challenge);
    const { error } = await sb.auth.setSession({
      access_token: data.access_token,
      refresh_token: data.refresh_token
    });
    if (error) throw error;
    return data;
  }
};
var ERR = {
  insufficient_funds: "\u041D\u0435 \u0445\u0432\u0430\u0442\u0430\u0435\u0442 \u0434\u0435\u043D\u0435\u0433",
  already_owned: "\u0423\u0436\u0435 \u043A\u0443\u043F\u043B\u0435\u043D\u043E",
  story_property: "\u042D\u0442\u043E\u0442 \u0434\u043E\u043C \u043D\u0435\u043B\u044C\u0437\u044F \u043A\u0443\u043F\u0438\u0442\u044C",
  already_started: "\u0420\u0430\u0431\u043E\u0442\u0430 \u0443\u0436\u0435 \u0437\u0430\u043F\u0443\u0449\u0435\u043D\u0430",
  locked: "\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u0432\u044B\u043F\u043E\u043B\u043D\u0438\u0442\u0435 \u043F\u0440\u0435\u0434\u044B\u0434\u0443\u0449\u0443\u044E \u0440\u0430\u0431\u043E\u0442\u0443",
  no_tool: "\u041D\u0435 \u0445\u0432\u0430\u0442\u0430\u0435\u0442 \u0438\u043D\u0441\u0442\u0440\u0443\u043C\u0435\u043D\u0442\u0430",
  not_owner: "\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u043A\u0443\u043F\u0438\u0442\u0435 \u043E\u0431\u044A\u0435\u043A\u0442",
  bad_level: "\u0423\u0440\u043E\u0432\u0435\u043D\u044C \u0443\u0436\u0435 \u0438\u0437\u043C\u0435\u043D\u0438\u043B\u0441\u044F, \u043E\u0431\u043D\u043E\u0432\u0438\u0442\u0435 \u044D\u043A\u0440\u0430\u043D",
  not_complete: "\u0417\u0430\u0434\u0430\u043D\u0438\u0435 \u043D\u0435 \u0432\u044B\u043F\u043E\u043B\u043D\u0435\u043D\u043E",
  already_claimed: "\u041D\u0430\u0433\u0440\u0430\u0434\u0430 \u0443\u0436\u0435 \u043F\u043E\u043B\u0443\u0447\u0435\u043D\u0430",
  not_authenticated: "\u041D\u0443\u0436\u043D\u043E \u0432\u043E\u0439\u0442\u0438 \u0437\u0430\u043D\u043E\u0432\u043E",
  minigame_cooldown: "\u042D\u0442\u0430 \u043C\u0438\u043D\u0438-\u0438\u0433\u0440\u0430 \u043F\u043E\u043A\u0430 \u043D\u0430 \u043F\u0430\u0443\u0437\u0435. \u041F\u043E\u0434\u043E\u0436\u0434\u0438\u0442\u0435 3 \u043C\u0438\u043D\u0443\u0442\u044B.",
  minigame_in_progress: "\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u0437\u0430\u0432\u0435\u0440\u0448\u0438\u0442\u0435 \u0442\u0435\u043A\u0443\u0449\u0443\u044E \u043C\u0438\u043D\u0438-\u0438\u0433\u0440\u0443.",
  minigame_session_expired: "\u0412\u0440\u0435\u043C\u044F \u0438\u0433\u0440\u043E\u0432\u043E\u0439 \u0441\u0435\u0441\u0441\u0438\u0438 \u0438\u0441\u0442\u0435\u043A\u043B\u043E. \u0417\u0430\u043F\u0443\u0441\u0442\u0438\u0442\u0435 \u0438\u0433\u0440\u0443 \u0437\u0430\u043D\u043E\u0432\u043E.",
  minigame_too_fast: "\u0421\u043B\u0438\u0448\u043A\u043E\u043C \u0431\u044B\u0441\u0442\u0440\u043E. \u0417\u0430\u0432\u0435\u0440\u0448\u0438\u0442\u0435 \u043C\u0438\u043D\u0438-\u0438\u0433\u0440\u0443 \u0434\u043E \u043A\u043E\u043D\u0446\u0430.",
  bad_event_choice: "\u0422\u0430\u043A\u043E\u0433\u043E \u0432\u0430\u0440\u0438\u0430\u043D\u0442\u0430 \u043D\u0435\u0442",
  event_not_active: "\u042D\u0442\u043E \u0441\u043E\u0431\u044B\u0442\u0438\u0435 \u0443\u0436\u0435 \u0437\u0430\u0432\u0435\u0440\u0448\u0435\u043D\u043E \u0438\u043B\u0438 \u0443\u0441\u0442\u0430\u0440\u0435\u043B\u043E.",
  unknown_business: "\u0422\u0430\u043A\u043E\u0433\u043E \u043F\u0440\u0435\u0434\u043F\u0440\u0438\u044F\u0442\u0438\u044F \u043D\u0435\u0442 \u0432 \u043A\u0430\u0442\u0430\u043B\u043E\u0433\u0435",
  object_unavailable: "\u042D\u0442\u043E\u0442 \u043E\u0431\u044A\u0435\u043A\u0442 \u0432\u0440\u0435\u043C\u0435\u043D\u043D\u043E \u0441\u043D\u044F\u0442 \u0441 \u043F\u0440\u043E\u0434\u0430\u0436\u0438",
  level_too_low: "\u041F\u043E\u043A\u0430 \u043D\u0435 \u0445\u0432\u0430\u0442\u0430\u0435\u0442 \u0443\u0440\u043E\u0432\u043D\u044F \u0440\u0435\u043F\u0443\u0442\u0430\u0446\u0438\u0438 \u0434\u043B\u044F \u044D\u0442\u043E\u0433\u043E \u0431\u0438\u0437\u043D\u0435\u0441\u0430",
  max_level: "\u041F\u0440\u0435\u0434\u043F\u0440\u0438\u044F\u0442\u0438\u0435 \u0443\u0436\u0435 \u0443\u043B\u0443\u0447\u0448\u0435\u043D\u043E \u0434\u043E \u043C\u0430\u043A\u0441\u0438\u043C\u0430\u043B\u044C\u043D\u043E\u0433\u043E \u0443\u0440\u043E\u0432\u043D\u044F",
  locked_avatar: "\u042D\u0442\u043E\u0442 \u0430\u0432\u0430\u0442\u0430\u0440 \u0435\u0449\u0451 \u043D\u0435 \u0440\u0430\u0437\u0431\u043B\u043E\u043A\u0438\u0440\u043E\u0432\u0430\u043D",
  locked_frame: "\u042D\u0442\u0430 \u0440\u0430\u043C\u043A\u0430 \u0435\u0449\u0451 \u043D\u0435 \u0440\u0430\u0437\u0431\u043B\u043E\u043A\u0438\u0440\u043E\u0432\u0430\u043D\u0430",
  invalid_avatar: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u044B\u0439 \u0441\u0438\u0441\u0442\u0435\u043C\u043D\u044B\u0439 \u0430\u0432\u0430\u0442\u0430\u0440",
  invalid_avatar_frame: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u0430\u044F \u0440\u0430\u043C\u043A\u0430",
  invalid_avatar_data: "\u041D\u0435 \u0443\u0434\u0430\u043B\u043E\u0441\u044C \u043F\u0440\u043E\u0432\u0435\u0440\u0438\u0442\u044C \u0438\u0437\u043E\u0431\u0440\u0430\u0436\u0435\u043D\u0438\u0435 \u0430\u0432\u0430\u0442\u0430\u0440\u0430",
  invalid_avatar_kind: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u044B\u0439 \u0442\u0438\u043F \u0430\u0432\u0430\u0442\u0430\u0440\u0430",
  bad_racing_mode: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u044B\u0439 \u0440\u0435\u0436\u0438\u043C \u0433\u043E\u043D\u043A\u0438",
  bad_racing_difficulty: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u0430\u044F \u0441\u043B\u043E\u0436\u043D\u043E\u0441\u0442\u044C \u0442\u0440\u0430\u0441\u0441\u044B",
  racing_track_unavailable: "\u042D\u0442\u0430 \u0442\u0440\u0430\u0441\u0441\u0430 \u0432\u0440\u0435\u043C\u0435\u043D\u043D\u043E \u043D\u0435\u0434\u043E\u0441\u0442\u0443\u043F\u043D\u0430",
  racing_car_not_owned: "\u042D\u0442\u0430 \u043C\u0430\u0448\u0438\u043D\u0430 \u043D\u0435 \u043F\u0440\u0438\u043D\u0430\u0434\u043B\u0435\u0436\u0438\u0442 \u0432\u0430\u043C \u0438\u043B\u0438 \u0441\u0435\u0439\u0447\u0430\u0441 \u043D\u0435\u0434\u043E\u0441\u0442\u0443\u043F\u043D\u0430",
  racing_car_broken: "\u042D\u0442\u0430 \u043C\u0430\u0448\u0438\u043D\u0430 \u0442\u0440\u0435\u0431\u0443\u0435\u0442 \u0440\u0435\u043C\u043E\u043D\u0442\u0430 \u043F\u0435\u0440\u0435\u0434 \u0433\u043E\u043D\u043A\u043E\u0439",
  racing_in_progress: "\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u0437\u0430\u0432\u0435\u0440\u0448\u0438\u0442\u0435 \u0442\u0435\u043A\u0443\u0449\u0438\u0439 \u0437\u0430\u0435\u0437\u0434",
  racing_cooldown: "\u041D\u0435\u0431\u043E\u043B\u044C\u0448\u0430\u044F \u043F\u0430\u0443\u0437\u0430 \u043F\u0435\u0440\u0435\u0434 \u0441\u043B\u0435\u0434\u0443\u044E\u0449\u0438\u043C \u0437\u0430\u0435\u0437\u0434\u043E\u043C. \u041F\u043E\u043F\u0440\u043E\u0431\u0443\u0439\u0442\u0435 \u0447\u0435\u0440\u0435\u0437 \u043F\u0430\u0440\u0443 \u043C\u0438\u043D\u0443\u0442.",
  racing_session_not_found: "\u0413\u043E\u043D\u043E\u0447\u043D\u0430\u044F \u0441\u0435\u0441\u0441\u0438\u044F \u043D\u0435 \u043D\u0430\u0439\u0434\u0435\u043D\u0430",
  racing_session_expired: "\u0412\u0440\u0435\u043C\u044F \u0433\u043E\u043D\u043E\u0447\u043D\u043E\u0439 \u0441\u0435\u0441\u0441\u0438\u0438 \u0438\u0441\u0442\u0435\u043A\u043B\u043E",
  racing_paused: "\u0421\u043D\u0430\u0447\u0430\u043B\u0430 \u0432\u043E\u0437\u043E\u0431\u043D\u043E\u0432\u0438\u0442\u0435 \u0437\u0430\u0435\u0437\u0434",
  racing_too_fast: "\u0417\u0430\u0435\u0437\u0434 \u0437\u0430\u0432\u0435\u0440\u0448\u0438\u043B\u0441\u044F \u0441\u043B\u0438\u0448\u043A\u043E\u043C \u0431\u044B\u0441\u0442\u0440\u043E",
  racing_not_finished: "\u0422\u0440\u0430\u0441\u0441\u0430 \u0435\u0449\u0451 \u043D\u0435 \u043F\u0440\u043E\u0439\u0434\u0435\u043D\u0430",
  bad_racing_actions: "\u041D\u0435 \u0443\u0434\u0430\u043B\u043E\u0441\u044C \u043F\u0440\u043E\u0432\u0435\u0440\u0438\u0442\u044C \u0443\u043F\u0440\u0430\u0432\u043B\u0435\u043D\u0438\u0435 \u0432 \u0437\u0430\u0435\u0437\u0434\u0435",
  bad_racing_action: "\u041D\u0435\u043A\u043E\u0440\u0440\u0435\u043A\u0442\u043D\u044B\u0435 \u0434\u0430\u043D\u043D\u044B\u0435 \u0443\u043F\u0440\u0430\u0432\u043B\u0435\u043D\u0438\u044F",
  impossible_racing_control: "\u0421\u043B\u0438\u0448\u043A\u043E\u043C \u0447\u0430\u0441\u0442\u044B\u0435 \u0438\u043B\u0438 \u043D\u0435\u0432\u043E\u0437\u043C\u043E\u0436\u043D\u044B\u0435 \u043F\u0435\u0440\u0435\u043A\u043B\u044E\u0447\u0435\u043D\u0438\u044F \u043F\u043E\u043B\u043E\u0441",
  bad_racing_session: "\u041D\u0435\u043A\u043E\u0440\u0440\u0435\u043A\u0442\u043D\u0430\u044F \u0433\u043E\u043D\u043E\u0447\u043D\u0430\u044F \u0441\u0435\u0441\u0441\u0438\u044F",
  bad_racing_metric: "\u041D\u0435\u0438\u0437\u0432\u0435\u0441\u0442\u043D\u044B\u0439 \u0442\u0438\u043F \u0433\u043E\u043D\u043E\u0447\u043D\u043E\u0433\u043E \u0440\u0435\u0439\u0442\u0438\u043D\u0433\u0430",
  partner_task_unavailable: "\u041F\u0430\u0440\u0442\u043D\u0451\u0440\u0441\u043A\u043E\u0435 \u0437\u0430\u0434\u0430\u043D\u0438\u0435 \u0431\u043E\u043B\u044C\u0448\u0435 \u043D\u0435\u0434\u043E\u0441\u0442\u0443\u043F\u043D\u043E",
  partner_task_already_pending: "\u0417\u0430\u0434\u0430\u043D\u0438\u0435 \u0443\u0436\u0435 \u043E\u0442\u043F\u0440\u0430\u0432\u043B\u0435\u043D\u043E \u043D\u0430 \u043F\u0440\u043E\u0432\u0435\u0440\u043A\u0443",
  partner_task_already_approved: "\u041D\u0430\u0433\u0440\u0430\u0434\u0430 \u0437\u0430 \u044D\u0442\u043E \u0437\u0430\u0434\u0430\u043D\u0438\u0435 \u0443\u0436\u0435 \u043F\u043E\u043B\u0443\u0447\u0435\u043D\u0430",
  proof_too_long: "\u041A\u043E\u043C\u043C\u0435\u043D\u0442\u0430\u0440\u0438\u0439 \u0441\u043B\u0438\u0448\u043A\u043E\u043C \u0434\u043B\u0438\u043D\u043D\u044B\u0439",
  stars_product_unavailable: "\u0422\u043E\u0432\u0430\u0440 \u0431\u043E\u043B\u044C\u0448\u0435 \u043D\u0435\u0434\u043E\u0441\u0442\u0443\u043F\u0435\u043D",
  stars_order_expired: "\u0421\u0447\u0451\u0442 \u0443\u0441\u0442\u0430\u0440\u0435\u043B. \u0421\u043E\u0437\u0434\u0430\u0439 \u043D\u043E\u0432\u044B\u0439 \u0441\u0447\u0451\u0442.",
  stars_order_pending: "\u0421\u0447\u0451\u0442 \u043D\u0430 \u044D\u0442\u043E\u0442 \u043F\u0440\u0435\u0434\u043C\u0435\u0442 \u0443\u0436\u0435 \u0441\u043E\u0437\u0434\u0430\u043D. \u0417\u0430\u0432\u0435\u0440\u0448\u0438 \u0438\u043B\u0438 \u0434\u043E\u0436\u0434\u0438\u0441\u044C \u0435\u0433\u043E \u0438\u0441\u0442\u0435\u0447\u0435\u043D\u0438\u044F.",
  stars_product_already_owned: "\u042D\u0442\u043E\u0442 \u043F\u0440\u0435\u0434\u043C\u0435\u0442 \u0443\u0436\u0435 \u0435\u0441\u0442\u044C \u0443 \u0432\u0430\u0441",
  invoice_unavailable: "\u041D\u0435 \u0443\u0434\u0430\u043B\u043E\u0441\u044C \u0441\u043E\u0437\u0434\u0430\u0442\u044C \u0441\u0447\u0451\u0442 Telegram Stars"
};
async function call(fn, args = {}) {
  const { data, error } = await sb.rpc(fn, args);
  if (error) {
    const e = new Error(ERR[error.message] || error.message);
    e.code = error.message;
    throw e;
  }
  return data;
}
var api = {
  bootstrap: () => call("game_bootstrap"),
  buyProperty: (id) => call("buy_property", { p_id: id }),
  startWork: (id) => call("start_work", { p_work: id }),
  buyTool: (id, toLevel) => call("buy_tool", { p_tool: id, p_to: toLevel }),
  claimTask: (id) => call("claim_task", { p_task: id }),
  claimDaily: () => call("claim_daily"),
  claimRent: (id = null) => call("claim_rent", { p_id: id }),
  startDistrict: (id) => call("start_district", { p_obj: id }),
  buyBusiness: (id) => call("buy_business", { p_business: id }),
  setMyTitle: (title) => call("set_my_title", { p_title: title }),
  talk: () => call("bump_talk"),
  readAll: () => call("mark_notifications_read"),
  resetMyGame: () => call("reset_my_game"),
  checkAchievements: () => call("check_my_achievements", { p_timezone_offset: (/* @__PURE__ */ new Date()).getTimezoneOffset() }),
  startMinigame: (id) => call("start_minigame", { p_game_id: id }),
  finishMinigame: (sessionId, score) => call("finish_minigame", { p_session_id: sessionId, p_score: score }),
  minigameStatus: () => call("get_minigame_status"),
  startRace: (mode, difficulty, carId) => call("start_race", {
    p_mode: mode,
    p_difficulty: difficulty || "normal",
    p_car_id: carId
  }),
  finishRace: (sessionId, actions = []) => call("finish_race", {
    p_session_id: sessionId,
    p_actions: actions
  }),
  pauseRace: (sessionId) => call("pause_race", { p_session_id: sessionId }),
  resumeRace: (sessionId) => call("resume_race", { p_session_id: sessionId }),
  abandonRace: (sessionId) => call("abandon_race", { p_session_id: sessionId }),
  racingStats: () => call("get_my_racing_stats"),
  racingLeaderboard: (metric = "distance", limit = 20) => call("get_racing_leaderboard", {
    p_metric: metric,
    p_limit: limit
  }),
  getRandomEvent: (weather = null, winter = false) => call("get_random_event", { p_weather: weather, p_winter: winter }),
  resolveRandomEvent: (eventId, choice) => call("resolve_random_event", { p_event_id: eventId, p_choice: choice }),
  myAchievementShelf: () => call("get_my_achievement_shelf"),
  setAchievementShelf: (ids) => call("set_my_achievement_shelf", { p_ids: ids }),
  myAchievements: async () => {
    const { data, error } = await sb.from("player_achievements").select("achievement_id, earned_at").order("earned_at", { ascending: false });
    if (error) throw error;
    return data || [];
  },
  catalog: async () => {
    const t = ["cat_properties", "cat_works", "cat_tools", "cat_tasks", "cat_cars", "cat_business"];
    const r = await Promise.all(t.map((n) => sb.from(n).select("*")));
    const failed = r.find((x) => x.error);
    if (failed) throw failed.error;
    return Object.fromEntries(t.map((n, i) => [n, r[i].data || []]));
  },
  partnerTasks: () => call("get_partner_tasks"),
  submitPartnerTask: (id, proofText = "") => call("submit_partner_task", {
    p_task_id: id,
    p_proof_text: proofText
  }),
  starsCatalog: () => call("get_stars_products"),
  myStarsOrders: () => call("get_my_stars_orders"),
  createStarsInvoice: async (productId) => {
    const { data, error } = await sb.functions.invoke("telegram-stars-invoice", {
      body: { product_id: productId }
    });
    if (error) throw error;
    if (data?.error === "purchase_cooldown") {
      throw new Error("\u041F\u043E\u0434\u043E\u0436\u0434\u0438 1 \u043C\u0438\u043D\u0443\u0442\u0443 \u043F\u0435\u0440\u0435\u0434 \u0441\u043B\u0435\u0434\u0443\u044E\u0449\u0435\u0439 \u043F\u043E\u043A\u0443\u043F\u043A\u043E\u0439.");
    }
    if (!data?.invoice_url) throw new Error("invoice_unavailable");
    return data;
  }
};
var social = {
  myVisitors: (limit = 30) => call("get_my_profile_visitors", { p_limit: limit }),
  leaderboard: (metric = "earned", limit = 50) => call("get_player_leaderboard", { p_metric: metric, p_limit: limit }),
  recordProfileVisit: (profileId) => call("record_profile_visit", { p_profile_id: profileId }),
  publicProfile: (profileId) => call("get_public_player_profile", { p_profile_id: profileId }).then((rows) => rows?.[0] || null),
  publicRacingStats: (profileId) => call("get_public_player_racing_stats", { p_profile_id: profileId }),
  updateMyProfile: (profile) => call("update_my_profile", {
    p_display_name: profile.display_name ?? null,
    p_bio: profile.bio ?? null,
    p_avatar_kind: profile.avatar_kind ?? null,
    p_avatar_data: profile.avatar_data ?? null,
    p_avatar_frame: profile.avatar_frame ?? null
  }),
  ratingSummary: (profileId = null) => call("get_profile_rating_summary", { p_profile_id: profileId }),
  rateProfile: (profileId, value) => call("set_profile_rating", { p_profile_id: profileId, p_value: value }),
  buyCar: (model) => call("buy_car", { p_model: model })
};
var market = {
  listings: () => call("market_listings"),
  myCars: () => call("market_my_cars"),
  myListings: () => call("market_my_listings"),
  myTrades: () => call("market_my_trades"),
  createListing: (carId, price) => call("market_create_listing", { p_car_id: carId, p_price: Math.floor(price) }),
  cancelListing: (listingId) => call("market_cancel_listing", { p_listing_id: listingId }),
  buyListing: (listingId) => call("market_buy_listing", { p_listing_id: listingId }),
  buyCar: (model) => call("buy_car", { p_model: model }),
  moveCar: (carId, garageId) => call("move_car", { p_car: carId, p_garage: garageId }),
  tradeIn: (carId) => call("trade_in", { p_car: carId })
};
export {
  api,
  initializeNativeSocialLogin,
  iosTelegramAuth,
  linkGoogleToCurrentAccount,
  login,
  market,
  sb,
  signInWithGoogle,
  social
};
/*! Bundled license information:

@capacitor/core/dist/index.js:
  (*! Capacitor: https://capacitorjs.com/ - MIT License *)
*/
