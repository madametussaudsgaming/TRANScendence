const API_URL = "/api";

export interface AuthUser {
  id: number;
  email: string;
  username: string;
}

async function request<T = any>(endpoint: string, options: RequestInit = {}): Promise<T> {
  const response = await fetch(`${API_URL}${endpoint}`, {
    credentials: "include",
    headers: {
      "Content-Type": "application/json",
      ...options.headers,
    },
    ...options,
  });

  const data = await response.json();

  if (!response.ok) {
    throw new Error(
      data.errors?.join(", ") ||
      data.error ||
      "Something went wrong."
    );
  }

  return data;
}

export const authApi = {
  register: (details: {
    email: string;
    username: string;
    password: string;
    password_confirmation: string;
  }) =>
    request("/users", {
      method: "POST",
      body: JSON.stringify(details),
    }),

  login: (email: string, password: string) =>
    request("/login", {
      method: "POST",
      body: JSON.stringify({ email, password }),
    }),

  logout: () =>
    request("/logout", {
      method: "DELETE",
    }),

  me: () =>
  	request<{ success: boolean; user: AuthUser }>("/me"),
};