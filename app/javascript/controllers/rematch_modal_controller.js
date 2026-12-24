import { Controller } from "@hotwired/stimulus"
import * as bootstrap from "bootstrap"

export default class extends Controller {

  connect() {
    console.log("Connected to RematchModalController");
    document.body.classList.add("modal-open");
    this.element.setAttribute("style", "display: block");
    this.element.classList.add("show");
    if (document.getElementById("modal_backdrop") == undefined) {
      const backdrop = document.createElement("div");
      backdrop.id = "modal_backdrop";
      backdrop.className = "modal-backdrop fade show";
      document.body.appendChild(backdrop);
    }
  }
}
