export interface GitHubUser {
  login: string;
  id: number;
  avatar_url: string;
  html_url: string;
  name: string | null;
  company: string | null;
  blog: string | null;
  location: string | null;
  email: string | null;
  bio: string | null;
  twitter_username: string | null;
  public_repos: number;
  public_gists: number;
  followers: number;
  following: number;
  created_at: string;
  updated_at: string;
}

export interface GitHubRepo {
  id: number;
  name: string;
  full_name: string;
  owner: {
    login: string;
    avatar_url: string;
    html_url: string;
  };
  private: boolean;
  html_url: string;
  description: string | null;
  fork: boolean;
  url: string;
  created_at: string;
  updated_at: string;
  pushed_at: string;
  homepage: string | null;
  size: number;
  stargazers_count: number;
  watchers_count: number;
  language: string | null;
  forks_count: number;
  open_issues_count: number;
  license: {
    key: string;
    name: string;
    spdx_id: string;
  } | null;
  topics?: string[];
  default_branch: string;
}

export interface GitHubCommit {
  sha: string;
  commit: {
    author: {
      name: string;
      email: string;
      date: string;
    };
    message: string;
  };
  html_url: string;
  author: {
    login: string;
    avatar_url: string;
  } | null;
}

export interface GitHubIssue {
  id: number;
  number: number;
  title: string;
  state: 'open' | 'closed';
  user: {
    login: string;
    avatar_url: string;
  };
  created_at: string;
  updated_at: string;
  html_url: string;
  comments: number;
  pull_request?: object;
}

export interface GitHubEvent {
  id: string;
  type: string;
  actor: {
    login: string;
    avatar_url: string;
  };
  repo: {
    name: string;
    url: string;
  };
  payload: any;
  public: boolean;
  created_at: string;
}

export interface AuthStatus {
  connected: boolean;
  user?: GitHubUser;
  clientIdConfigured: boolean;
  callbackUrl: string;
  appUrl: string;
  error?: string;
}

export interface MeshPeer {
  id: string;
  callsign: string;
  role: string;
  battery: number;
  snr: number;
  hopsAway: number;
  online: boolean;
  lastSeen: number;
}

export interface LiveMeshMessage {
  id: string;
  packetId: string;
  senderId: string;
  senderCallsign: string;
  channel: string;
  targetId: string | null;
  body: string;
  hopLimit: number;
  hopsUsed: number;
  wantAck: boolean;
  ackStatus: 'acked' | 'relayed' | 'queued';
  timestamp: number;
}

export interface LiveSharedFile {
  id: string;
  fileName: string;
  mimeType: string;
  sizeBytes: number;
  sha256: string;
  senderId: string;
  senderCallsign: string;
  targetId?: string | null;
  targetCallsign?: string | null;
  mode: 'hybrid' | 'pure-lora';
  totalChunks: number;
  receivedChunks: number;
  timestamp: number;
  blobUrl?: string;
  verified?: boolean;
}

export interface FlutterSourceFile {
  path: string;
  content: string;
  size: number;
}
